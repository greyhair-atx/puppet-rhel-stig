# DISA STIG vulnerability IDs implemented by this class:
# RHEL 8: none directly
# RHEL 9:
#   V
# RHEL 10:
#   V-281361
class stigs::firewalld {
  file { 'stig directory /etc/firewalld':
    ensure => directory,
    path   => '/etc/firewalld',
  }
  if $facts['os']['release']['major'] =~ /^(9|10)$/ {
    include stigs::policy

    $firewalld_package = Package['firewalld']
    unless defined($firewalld_package) {
      custom::ensure_package('firewalld', 'installed')
    }

    file { 'stig directory /etc/firewalld/zones':
      ensure  => directory,
      path    => '/etc/firewalld/zones',
      require => $firewalld_package,
    }

    file { 'stig /etc/firewalld/zones/drop.xml':
      ensure       => file,
      path         => '/etc/firewalld/zones/drop.xml',
      owner        => 'root',
      group        => 'root',
      mode         => '0644',
      backup       => '.puppet-bak',
      source       => stigs::source_candidates('puppet:///modules/stigs/firewalld/zones/drop.xml'),
      sourceselect => 'first',
      require      => File['stig directory /etc/firewalld/zones'],
      notify       => Exec['reload STIG firewalld configuration'],
    }

    file { 'stig /etc/firewalld/firewalld.conf':
      ensure       => file,
      path         => '/etc/firewalld/firewalld.conf',
      owner        => 'root',
      group        => 'root',
      mode         => '0644',
      source       => stigs::source_candidates('puppet:///modules/stigs/firewalld/firewalld.conf'),
      sourceselect => 'first',
      require      => File['stig /etc/firewalld/zones/drop.xml'],
      notify       => Exec['reload STIG firewalld configuration'],
    }

    exec { 'reload STIG firewalld configuration':
      command     => '/usr/bin/firewall-cmd --reload',
      onlyif      => '/usr/bin/firewall-cmd --state',
      refreshonly => true,
    }

    exec { 'allow SSH in the runtime firewalld drop zone':
      command => '/usr/bin/firewall-cmd --zone=drop --add-service=ssh',
      onlyif  => [
        '/usr/bin/firewall-cmd --state',
        '/usr/bin/firewall-cmd --permanent --zone=drop --query-service=ssh',
      ],
      unless  => '/usr/bin/firewall-cmd --zone=drop --query-service=ssh',
      require => Exec['reload STIG firewalld configuration'],
    }
  }
}
