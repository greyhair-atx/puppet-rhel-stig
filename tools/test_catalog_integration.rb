require 'puppet'
require 'tmpdir'
require 'fileutils'
require 'yaml'

ROOT = File.expand_path('..', __dir__).tr('\\', '/')

def compile(scratch, version, classes, extra_data = {}, extra_manifest: '')
  Dir.mktmpdir('catalog-', scratch) do |directory|
    FileUtils.mkdir_p("#{directory}/data")
    FileUtils.cp("#{ROOT}/hiera.yaml", "#{directory}/hiera.yaml")
    File.write("#{directory}/site.pp", File.read("#{ROOT}/manifests/site.pp") + "\n" + extra_manifest)
    File.write("#{directory}/data/common.yaml", {'classes' => classes}.merge(extra_data).to_yaml)
    name = File.basename(directory).tr('-', '_')
    environment = Puppet::Node::Environment.create(name.to_sym, ["#{ROOT}/modules"], "#{directory}/site.pp")
    loader = Puppet::Environments::StaticDirectory.new(name, directory, environment)
    Puppet.override(environments: loader) do
      facts = Puppet::Node::Facts.new('test.example', {
        'os' => {'family' => 'RedHat', 'name' => 'RedHat', 'release' => {'major' => version, 'minor' => '8'}},
        'custom_gui' => true,
        'mountpoints' => {'/' => {'size_bytes' => 10 * 1024**3}, '/var' => {'size_bytes' => 30 * 1024**3}},
      })
      node = Puppet::Node.new('test.example', facts: facts, environment: environment)
      node.trusted_data = {'authenticated' => 'remote', 'certname' => node.name, 'extensions' => {'pp_network' => 'network1'}}
      Puppet::Parser::Compiler.compile(node)
    end
  end
end

def expect_policy_failure(scratch, version, classes, expected, data = {}, extra_manifest: '')
  compile(scratch, version, classes, data, extra_manifest: extra_manifest)
  raise 'Expected conflicting policy to fail compilation'
rescue Puppet::Error => error
  raise unless error.message.include?('Conflicting package and service policy')

  expected.each do |resource, dependent|
    line = error.message.lines.find { |entry| entry.strip.start_with?(resource) }
    raise "Missing conflict between #{resource} and #{dependent}\n#{error.message}" unless line&.include?(dependent)
  end
end

def require_resource(catalog, title, dependency)
  resource = catalog.resource(title)
  requirements = [resource[:require]].flatten.compact.map(&:to_s)
  raise "#{title} must require #{dependency}" unless requirements.include?(dependency)
end

def check_linux_order(catalog, version)
  resources = catalog.to_ral
  graph = resources.relationship_graph
  cycles = graph.report_cycles_in_graph
  raise cycles if cycles

  ordering = {'Service[sshd.service]' => ['Package[policycoreutils]']}
  if version != '8'
    ordering['Service[firewalld.service]'] = ['File[stig /etc/firewalld/firewalld.conf]', 'File[stig /etc/firewalld/zones/drop.xml]']
    ordering['Exec[reload STIG firewalld configuration]'] = ['File[stig /etc/firewalld/zones/drop.xml]']
    ordering['Exec[allow SSH in the runtime firewalld drop zone]'] = ['Service[firewalld.service]']
  end
  if version == '10'
    ordering['Service[sshd.service]'] += ['Package[openssh-server]', 'File[stig /etc/ssh/sshd_config]']
    ordering['Service[rsyslog.service]'] = ['Package[rsyslog]', 'File[stig /etc/rsyslog.conf]']
  end
  ordering.each do |title, dependencies|
    actual = graph.dependencies(resources.resource(title)).map(&:ref)
    missing = dependencies - actual
    raise "#{title} is missing upstream dependencies #{missing.join(', ')}" unless missing.empty?
  end
end

Dir.mktmpdir do |scratch|
  Puppet.initialize_settings(['--confdir', scratch, '--vardir', "#{scratch}/var", '--logdir', "#{scratch}/log"])
  classes = %w[custom::branding custom::classification_banner custom::selinux_boolean custom::rpm_install custom::lvm_resize stigs::main]
  %w[8 9 10].each do |version|
    settings = {
      'custom::selinux_boolean::set_booleans' => {version => {'example_boolean' => 'on'}},
      'custom::rpm_install::rpms' => %w[policycoreutils postfix gnome-shell-extension-classification-banner],
    }
    [classes, classes.reverse].each do |class_order|
      catalog = compile(scratch, version, class_order, settings)
      dconf_directories = catalog.resources.count { |r| r.type == 'File' && r[:path] == '/etc/dconf' }
      raise 'Expected one shared /etc/dconf resource' unless dconf_directories == 1
      lvm = catalog.resource('Exec', 'resize custom LVM partitions')
      raise 'Missing LVM resize command' unless lvm[:command].end_with?('/ 24G /var 24G')
      raise 'SSSD evidence should not refresh a service' if catalog.resource('File', 'stig /etc/sssd/sssd.conf')[:notify]
      if version != '8'
        require_resource(catalog, 'File[stig /etc/firewalld/firewalld.conf]', 'File[stig /etc/firewalld/zones/drop.xml]')
        require_resource(catalog, 'File[stig /etc/sudoers]', 'Package[sudo]')
      end
      if version == '10'
        require_resource(catalog, 'Exec[generate initial SSH host keys]', 'Package[openssh-server]')
        require_resource(catalog, 'File[stig /etc/ssh/sshd_config]', 'Exec[generate initial SSH host keys]')
        require_resource(catalog, 'File[stig /etc/rsyslog.conf]', 'Package[rsyslog]')
      end
      check_linux_order(catalog, version) if Puppet.features.posix?
    end
    puts "PASS RHEL #{version}: catalog composition and dependencies in both classification orders"

    conflicts = {
      'audit' => 'Service[auditd.service]',
      'fapolicyd' => 'Service[fapolicyd.service]',
      'rsyslog' => 'Service[rsyslog.service]',
      'usbguard' => 'Service[usbguard.service]',
    }
    if version == '8'
      conflicts.merge!({
        'firewalld.noarch' => 'Service[firewalld.service]',
        'openssh-server.x86_64' => 'Service[sshd.service]',
        'rng-tools' => 'Service[rngd.service]',
      })
    else
      conflicts.merge!({
        'chrony' => 'Service[chronyd.service]',
        'firewalld' => 'Service[firewalld.service]',
        'openssh-server' => 'Service[sshd.service]',
        'pcsc-lite' => version == '9' ? 'Service[pcscd.service]' : 'Service[pcscd.socket]',
        'sudo' => 'File[stig /etc/sudoers]',
      })
      conflicts['rsyslog-gnutls'] = 'File[stig /etc/rsyslog.conf]' if version == '10'
    end
    overrides = conflicts.transform_values { {'ensure' => 'absent'} }
    expected_errors = conflicts.transform_keys { |package| "Package[#{package}]" }
    expect_policy_failure(scratch, version, ['stigs::main'], expected_errors,
                          {'stigs::packages::package_overrides' => overrides})
    puts "PASS RHEL #{version}: reports all conflicting package removals together"
  end

  removal = {'stigs::packages::package_overrides' => {'usbguard' => {'ensure' => 'absent'}}}
  [%w[stigs::packages stigs::services], %w[stigs::services stigs::packages]].each do |class_order|
    expect_policy_failure(scratch, '9', class_order, {'Package[usbguard]' => 'Service[usbguard.service]'}, removal)
  end
  package_only = compile(scratch, '9', ['stigs::packages'], removal)
  raise 'Expected a package-only removal to compile' unless package_only.resource('Package', 'usbguard')[:ensure] == 'absent'

  expect_policy_failure(scratch, '9', ['stigs::main'],
                        {'Package[usbguard]' => 'Service[usbguard.service]'},
                        extra_manifest: "Package <| title == 'usbguard' |> { ensure => absent }")

  expect_policy_failure(scratch, '10', ['stigs::main'],
                        {'Service[pcscd.service]' => 'Service[pcscd.socket] (socket activation)'},
                        extra_manifest: "service { 'pcscd': ensure => stopped, enable => 'mask' }")
  expect_policy_failure(scratch, '9', ['stigs::main'],
                        {'Service[debug-shell.service]' => 'Service[debug-shell] (activation requested)'},
                        extra_manifest: "service { 'debug-shell': ensure => running }")
  compile(scratch, '10', ['stigs::main'], extra_manifest: "service { 'pcscd': enable => false }")
  compile(scratch, '9', [], extra_manifest: "service { 'manual': ensure => stopped, enable => true }")
  begin
    compile(scratch, '9', [], extra_manifest: "assert_type(Stigs::UnitState, {ensure => running, masked => true})")
    raise 'Expected the unit state type to reject running and masked'
  rescue Puppet::Error => error
    raise unless error.message.include?('assert_type')
  end
  puts 'PASS unit activation conflicts and valid enablement combinations'

  expect_policy_failure(scratch, '9', ['custom::rpm_install'],
                        {'Package[site-tool]' => 'File[/etc/site-tool.conf]'},
                        {'custom::rpm_install::xrpms' => ['site-tool']},
                        extra_manifest: "file { '/etc/site-tool.conf': ensure => file, require => Package['site-tool'] }")
  puts 'PASS checks configuration prerequisites declared after class assignment'

  [%w[stigs::main custom::rpm_install], %w[custom::rpm_install stigs::main]].each do |class_order|
    begin
      compile(scratch, '9', class_order, {'custom::rpm_install::xrpms' => ['postfix']})
      raise 'Expected conflicting package states to fail compilation'
    rescue Puppet::Error => error
      raise unless error.message.include?("Conflicting package states for 'postfix'")
    end
  end
  puts 'PASS conflicting package states in both classification orders'
end
