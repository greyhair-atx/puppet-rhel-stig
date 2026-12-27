[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Split-Path -Parent $PSScriptRoot),
    [string[]]$ModuleName
)

$ErrorActionPreference = 'Stop'

$chromeCandidates = @(
    (Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe'),
    (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe')
)
$chrome = $chromeCandidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
if (-not $chrome) {
    throw 'Google Chrome or Microsoft Edge is required to generate the PDF documentation.'
}

$docDirectory = Join-Path $RepositoryRoot 'doc'
$scratchDirectory = Join-Path $RepositoryRoot '.ps_sandbox\custom-module-docs'
$profileDirectory = Join-Path $scratchDirectory 'browser-profile'
New-Item -ItemType Directory -Force -Path $docDirectory, $scratchDirectory, $profileDirectory | Out-Null

function ConvertTo-HtmlText {
    param([AllowEmptyString()][string]$Text)
    [System.Net.WebUtility]::HtmlEncode($Text)
}

function Get-ModuleLayout {
    param([string[]]$Files)
    $lines = @('modules/custom/')
    foreach ($file in $Files) {
        $lines += "  $($file.Replace('\', '/'))"
    }
    $lines -join "`n"
}

$modules = @(
    @{
        Name = 'SELinux Boolean'
        FileName = 'Puppet_SELinux_Boolean_RHEL8-10.pdf'
        Purpose = 'Manage active and persistent SELinux boolean settings from OS-keyed Hiera data on RHEL 8, 9, and 10.'
        Behavior = 'Hiera deep-merges boolean entries and the class selects the current RHEL major version. Quote OS keys and on/off values. The helper checks active and saved values, runs setsebool -P only on drift, and verifies convergence. Disabled SELinux, unknown booleans, and command failures fail the resource. The class shares required packages with custom::rpm_install and stigs::packages when states agree. A removal request for a required package fails compilation. An empty hash retains inherited entries.'
        Configuration = @'
# Environment Hiera; examples, not prescribed policy.
classes:
  - custom::selinux_boolean

custom::selinux_boolean::set_booleans:
  '8':
    httpd_can_network_connect: 'on'
    httpd_enable_homedirs: 'off'
  '9':
    httpd_can_network_connect: 'off'
    httpd_enable_homedirs: 'on'
  '10':
    httpd_can_network_connect: 'off'
'@
        Files = @('manifests/selinux_boolean.pp', 'files/selinux/selinux_boolean.rb', 'functions/source_candidates.pp', 'functions/ensure_package.pp', 'manifests/rpm_install.pp', 'data/common.yaml')
    },
    @{
        Name = 'Dnsmasq'
        FileName = 'Puppet_Dnsmasq_RHEL8-10.pdf'
        Purpose = 'Install dnsmasq and manage its main and project-specific configuration on RHEL 8, 9, and 10.'
        Behavior = 'Both configuration files select network node (trusted certname), network project, network role, network default, then shared default. Overrides sit beside the default with .<network>.<certname>, .<network>.<project>, .<network>.<role>, or .<network> suffixes. Each level tries an optional OS major version suffix before the network suffix, then the generic file. Missing network tries the OS shared default, then the generic shared default. Invalid path identifiers fail catalog compilation. Puppet includes rpm_install, avoids duplicate package ownership, and rejects dnsmasq in xrpms. Configuration files are root-owned with mode 0644; changes notify the enabled, running dnsmasq service. The shipped default project configuration contains comments only.'
        Configuration = @'
include custom::dnsmasq

# Set trusted certificate extensions pp_network and pp_project.
# Copy files/dnsmasq/dnsmasq.d/custom.conf.example to
# files/dnsmasq/dnsmasq.d/custom.conf.<pp_network>.<pp_project>.
# Example project setting:
server=/project.example/192.0.2.53

# Keep dnsmasq out of custom::rpm_install::xrpms.
'@
        Files = @('manifests/dnsmasq.pp', 'files/dnsmasq/dnsmasq.conf', 'files/dnsmasq/dnsmasq.d/custom.conf', 'files/dnsmasq/dnsmasq.d/custom.conf.example', 'manifests/rpm_install.pp', 'data/common.yaml')
    },
    @{
        Name = 'Branding'
        FileName = 'Puppet_Branding_RHEL8-10.pdf'
        Purpose = 'Install a site logo and apply it to the GNOME login screen on graphical RHEL systems.'
        Behavior = 'The custom_gui fact gates graphical changes unless manage_gui overrides it. Place the default logo at modules/custom/files/branding/corp-logo.png, or provide a valid override. Source lookup tries the node, project, role, network and shared tiers, with an OS-specific candidate first at each tier. OpenVox writes and locks the GDM logo key. The shared dconf directory class lets branding and stigs::main manage the same host.'
        Configuration = @'
classes:
  - custom::branding

# Optional example values
custom::branding::logo_source: >-
  puppet:///modules/custom/branding/corp-logo.png
custom::branding::logo_path: /usr/local/share/corp/corp-logo.png
'@
        Files = @('manifests/branding.pp', 'manifests/dconf.pp', 'manifests/dconf/directories.pp', 'functions/source_candidates.pp', 'templates/override-logo.epp', 'files/branding/README.md')
    },
    @{
        Name = 'Classification Banner'
        FileName = 'Puppet_Classification_Banner_RHEL8-10.pdf'
        Purpose = 'Install and configure the GNOME classification banner for login and local user sessions.'
        Behavior = 'A trusted pp_network value selects one of four typed banner profiles. Graphical management requires RHEL 8.6 or newer on RHEL 8. OpenVox installs or reuses the extension RPM, manages the GDM and local dconf keys and locks, and refreshes dconf. The banner and STIG classes share the dconf directories. Use the site-approved banner text and colors in network_profiles.'
        Configuration = @'
classes:
  - custom::classification_banner

# Trusted pp_network selects network1 through network4.
# Set custom::classification_banner::network_profiles
# in Hiera to supply site-specific profiles.
'@
        Files = @('manifests/classification_banner.pp', 'manifests/dconf.pp', 'manifests/dconf/directories.pp', 'functions/ensure_package.pp', 'templates/classification-banner.epp')
    },
    @{
        Name = 'Dconf Support'
        FileName = 'Puppet_Dconf_RHEL8-10.pdf'
        Purpose = 'Provide the shared dconf directories and refresh command used by graphical custom classes.'
        Behavior = 'custom::dconf::directories owns /etc/dconf, the database directory and the local database and lock directories. Both custom::dconf and stigs::dconf include it. The custom support class adds GDM directories and its refresh-only dconf update command. Branding and classification banners bring in this support when GUI management is active.'
        Configuration = @'
# Assign the consuming class in Hiera.
classes:
  - custom::branding
  - custom::classification_banner
'@
        Files = @('manifests/dconf.pp', 'manifests/dconf/directories.pp')
    },
    @{
        Name = 'Controlled Hosts'
        FileName = 'Puppet_Hosts_RHEL8-10.pdf'
        Purpose = 'Maintain the workstation, OpenVox server, and additional controlled records in /etc/hosts.'
        Behavior = 'Site/network defaults and explicit project overrides are merged before Puppet renders a protected records file. A Ruby helper updates only the Puppet-controlled block in /etc/hosts and provides an idempotent check mode.'
        Configuration = @'
include custom::hosts

custom::hosts::site_defaults:
  openvox_entry:
    ip: 192.0.2.10
    fqdn: openvox.example.test
    hostname: openvox
    alias: puppet
  additional_entries: []
'@
        Files = @('manifests/hosts.pp', 'types/hostentry.pp', 'files/ces-puppet-hosts.rb')
    },
    @{
        Name = 'Log Rotation'
        FileName = 'Puppet_Logrotate_RHEL8-10.pdf'
        Purpose = 'Manage the main logrotate configuration and the rsyslog rotation policy.'
        Behavior = 'Both files use the standard custom source-candidate order, allowing network node (certname), network project, network role, and network default variants while retaining common defaults. Each level tries the OS-specific file before the generic file.'
        Configuration = @'
include custom::logrotate
'@
        Files = @('manifests/logrotate.pp', 'functions/source_candidates.pp', 'files/etc/logrotate.conf', 'files/etc/logrotate.d/rsyslog')
    },
    @{
        Name = 'LVM Resize'
        FileName = 'Puppet_LVM_Resize_RHEL8-10.pdf'
        Purpose = 'Grow configured LVM-backed filesystems when their current Facter size is below the desired target.'
        Behavior = 'The default targets are / and /var at 24 GiB each. Every configured mount must appear in the Facter mountpoints fact. If any target is undersized, a live check verifies that all configured targets use LVM, share one volume group and have enough free capacity. lvextend --resizefs grows undersized logical volumes and filesystems. Configure only real mount points and use whole-GiB targets.'
        Configuration = @'
classes:
  - custom::lvm_resize

custom::lvm_resize::partitions:
  - mount: /
    size: 24G
  - mount: /var
    size: 24G
'@
        Files = @('manifests/lvm_resize.pp', 'functions/source_candidates.pp', 'files/lvm_resize/check_lvm_resize.sh', 'files/lvm_resize/resize_lvm.sh')
    },
    @{
        Name = 'Puppet Agent Timer'
        FileName = 'Puppet_Agent_Timer_RHEL8-10.pdf'
        Purpose = 'Install and enable a business-hours-aware systemd timer for Puppet agent runs.'
        Behavior = 'Puppet manages the service and timer units through the standard source-candidate order. Unit changes trigger systemctl daemon-reload and refresh the enabled timer.'
        Configuration = @'
include custom::puppet_timer
'@
        Files = @('manifests/puppet_timer.pp', 'functions/source_candidates.pp', 'files/puppet_timer/ces-puppet-agent-run.service', 'files/puppet_timer/ces-puppet-agent-run.timer')
    },
    @{
        Name = 'DNS Resolver'
        FileName = 'Puppet_Resolver_RHEL8-10.pdf'
        Purpose = 'Manage a static resolver configuration and prevent NetworkManager from replacing it.'
        Behavior = 'Project settings explicitly override site/network defaults. Puppet configures NetworkManager for unmanaged resolver handling and renders /etc/resolv.conf with one or more nameservers and an optional search line.'
        Configuration = @'
include custom::resolver

custom::resolver::site_defaults:
  custom_ns:
    - 192.0.2.53
    - 192.0.2.54
  custom_search:
    - example.test
'@
        Files = @('manifests/resolver.pp', 'templates/resolv.conf.epp')
    },
    @{
        Name = 'RPM Installation'
        FileName = 'Puppet_RPM_Install_RHEL8-10.pdf'
        Purpose = 'Install and remove package names supplied through Hiera.'
        Behavior = 'Hiera merges the rpms and xrpms arrays uniquely. A package named in both lists fails compilation. Custom and STIG classes share a package declaration when states agree. The final catalog check rejects removing a package needed by an active managed service or a declared configuration prerequisite. For a package owned by the STIG baseline, use stigs::packages::package_overrides and check the dependent unit policy.'
        Configuration = @'
classes:
  - custom::rpm_install

# Replace these example package names with site values.
custom::rpm_install::rpms:
  - package-one
custom::rpm_install::xrpms:
  - unwanted-package
'@
        Files = @('manifests/rpm_install.pp', 'functions/ensure_package.pp', 'data/common.yaml')
    },
    @{
        Name = 'STIG Package and Service Policy'
        FileName = 'Puppet_STIG_Package_Service_Policy_RHEL8-10.pdf'
        Platform = 'RHEL 8 / 9 / 10'
        Purpose = 'Place package overrides in Hiera and resolve conflicts before OpenVox issues a new catalog.'
        Behavior = 'The final compiler check sees effective Hiera values and resource overrides. It reports requested removals that conflict with running or enabled units, declared file and exec package requirements, and mapped socket activation. Incompatible states fail compilation. A package-only catalog can remove a package that has no active requirement.'
        ExampleHeading = 'Example node override'
        Configuration = @'
# data/node/pc01.example.test.yaml
# Assumes no assigned class requires postfix.
stigs::packages::package_overrides:
  postfix:
    ensure: absent
'@
        RepositoryFiles = @('HIERA.md', 'manifests/site.pp', 'modules/stigs/manifests/packages.pp', 'modules/stigs/manifests/services.pp', 'modules/stigs/manifests/policy.pp', 'tools/test_catalog_integration.rb')
        NotesHeading = 'Choose the scope and check the catalog'
        Notes = @(
            @{
                Heading = 'Set an override in the test environment'
                Text = 'Use data/node/<certname>.yaml for one agent or data/role/<role>.yaml for a group. A network-qualified file such as data/role/A1.workstation.yaml scopes the setting to that network. Package overrides deep-merge. Use an exact key from the release defaults. For example, RHEL 8 uses openssh-server.x86_64 and firewalld.noarch.'
            },
            @{
                Heading = 'Example of a rejected PC/SC removal'
                Text = 'With stigs::main, this RHEL 9 or 10 override conflicts with the running pcscd.service or pcscd.socket, respectively. A package-only classification can accept it. To keep the rest of the baseline, an approved role-specific code change must also address the unit policy. The current module has no per-node service override. Stopping the unit on the host does not change the compiled policy. On RHEL 8, pcsc-lite is outside the STIG override map.'
                Code = @'
stigs::packages::package_overrides:
  pcsc-lite:
    ensure: absent
'@
            },
            @{
                Heading = 'Diagnose the effective settings'
                Text = 'On the server, use the target environment and node facts. Confirm network-qualified results with a real test agent and its trusted certificate data. Review the resources listed in any compiler error. For example, removing sudo conflicts with the managed sudoers validator on RHEL 9 and 10. Run the integration test from the checkout with Puppet Ruby before promotion.'
                Code = @'
puppet lookup stigs::packages::package_overrides \
  --node pc01.example.test --environment test --explain
ruby tools/test_catalog_integration.rb
'@
            }
        )
        References = @(
            @{ Label = 'Puppet lookup command'; Url = 'https://help.puppet.com/core/current/Content/PuppetCore/using_puppet_lookup.htm' },
            @{ Label = 'Puppet resource relationships'; Url = 'https://help.puppet.com/core/current/Content/PuppetCore/lang_relationships.htm' }
        )
    },
    @{
        Name = 'STIG Firewalld Drop Zone'
        FileName = 'Puppet_STIG_Firewalld_Drop_Zone_RHEL9-10.pdf'
        Platform = 'RHEL 9 / 10'
        Purpose = 'Apply the managed default drop zone while retaining approved SSH and ICMP access.'
        Behavior = 'OpenVox writes the drop zone before firewalld.conf. Changes to either file reload an active daemon. The zone allows the standard SSH service and the listed ICMP messages through ICMP block inversion. It enables intra-zone forwarding. Interfaces or sources explicitly assigned elsewhere follow their assigned zone.'
        ExampleHeading = 'Classification and source example'
        Configuration = @'
# data/role/A1.workstation.yaml
classes:
  - stigs::main

# Optional RHEL 10 source override for this role:
# modules/stigs/files/firewalld/zones/
#   drop.xml.10.A1.workstation
'@
        RepositoryFiles = @('NETWORK_OVERRIDES.md', 'modules/stigs/manifests/firewalld.pp', 'modules/stigs/files/firewalld/firewalld.conf', 'modules/stigs/files/firewalld/firewalld.conf.10', 'modules/stigs/files/firewalld/zones/drop.xml')
        NotesHeading = 'Preserve and verify management access'
        Notes = @(
            @{
                Heading = 'Review the permanent zone'
                Text = 'The destination is /etc/firewalld/zones/drop.xml. The shared source is authoritative and a replacement creates drop.xml.puppet-bak beside it. Copy approved local rules into a repository source override before rollout. Place the override beside the default asset. The standard ssh service uses TCP port 22. For a different management port or a bound zone, use the applicable site rules.'
            },
            @{
                Heading = 'Verify on a test node'
                Text = 'Keep a recovery session available. Compare the runtime and permanent drop zone, confirm the expected interface or source uses it, and check a new SSH connection, ping and the OpenVox agent connection. These firewall queries are read-only.'
                Code = @'
sudo firewall-cmd --get-default-zone
sudo firewall-cmd --get-active-zones
sudo firewall-cmd --zone=drop --list-all
sudo firewall-cmd --permanent --zone=drop --list-all
sudo firewall-cmd --zone=drop --query-icmp-block-inversion
'@
            },
            @{
                Heading = 'Recover and persist the correction'
                Text = 'Use the recovery session to restore approved access if a rule fails. The previous zone is available in drop.xml.puppet-bak when a replacement created it. Correct the selected source in the test branch so later agent runs apply the same rules. Keep required rules in permanent configuration because a reload can discard runtime-only changes.'
            }
        )
        References = @(
            @{ Label = 'firewalld zone format'; Url = 'https://firewalld.org/documentation/man-pages/firewalld.zone.html' },
            @{ Label = 'firewall-cmd reference'; Url = 'https://firewalld.org/documentation/man-pages/firewall-cmd.html' }
        )
        AppendixFiles = @('modules/stigs/files/firewalld/zones/drop.xml')
    },
    @{
        Name = 'STIG Authentication and Configuration Validation'
        FileName = 'Puppet_STIG_Authentication_Validation_RHEL8-10.pdf'
        Platform = 'RHEL 8 / 9 / 10'
        Purpose = 'Document direct OpenVox PAM management, the Centrify login boundary and first-run configuration checks.'
        Behavior = 'OpenVox manages PAM files directly in this deployment. Centrify provides Active Directory login. The stock system-auth and password-auth templates default to local authentication. The site must supply and test its Centrify PAM integration. The SSSD files carry settings for STIG review and do not activate or restart SSSD.'
        ExampleHeading = 'Classification and PAM default'
        Configuration = @'
classes:
  - stigs::main

# Explicit form of the shipped setting for the
# rendered system-auth and password-auth stacks.
stigs::pam::include_sssd_rules: false
'@
        RepositoryFiles = @('modules/stigs/manifests/pam.pp', 'modules/stigs/templates/pam-auth.epp', 'modules/stigs/manifests/sssd.pp', 'modules/stigs/manifests/ssh.pp', 'modules/stigs/manifests/etc.pp')
        NotesHeading = 'Verify authentication and validate configuration'
        Notes = @(
            @{
                Heading = 'PAM and Centrify'
                Text = 'Assign PAM ownership to OpenVox and keep the approved Centrify integration in the deployed stack. The catalog does not run authselect or supply Centrify PAM rules. The include_sssd_rules setting controls the two rendered stacks, while separate PAM service files have their own contents. On a test node, verify a new Centrify login and a local recovery login after applying the intended files.'
            },
            @{
                Heading = 'SSSD files for review'
                Text = 'The catalog manages /etc/sssd/sssd.conf and /etc/sssd/conf.d/certificate_verification.conf. The main file validator rejects replacement if SSSD is active or the existing file configures a domain. The SSSD files document the configured settings. Centrify authentication and access controls need their own evidence.'
            },
            @{
                Heading = 'First-run validation and service order'
                Text = 'On RHEL 10, OpenVox installs openssh-server and prepares host keys with sshd-keygen.target when needed before checking the candidate SSH configuration. It installs rsyslog and rsyslog-gnutls before validating rsyslog.conf. Both configurations are validated before the corresponding service action. On RHEL 9 and 10, OpenVox installs sudo before checking sudoers. Inspect validator failures and fix the selected source in the test branch.'
                Code = @'
# Read-only checks of the installed files on the test node
sudo /usr/sbin/sshd -t
sudo /usr/sbin/rsyslogd -N1
sudo /usr/sbin/visudo -c
'@
            }
        )
        References = @(
            @{ Label = 'Red Hat authselect documentation'; Url = 'https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/9/html/configuring_authentication_and_authorization_in_rhel/configuring-user-authentication-using-authselect_configuring-authentication-and-authorization-in-rhel' },
            @{ Label = 'Red Hat OpenSSH documentation'; Url = 'https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/html/securing_networks/using-secure-communications-between-two-systems-with-openssh' }
        )
    }
)

$css = @'
@page {
  size: Letter landscape;
  margin: 0.42in 0.52in 0.42in 0.52in;
  @bottom-right { content: counter(page) " / " counter(pages); color: #56606a; font: 8pt Arial, sans-serif; }
}
* { box-sizing: border-box; }
body { margin: 0; color: #17202a; font-family: Arial, Helvetica, sans-serif; font-size: 10pt; line-height: 1.35; }
h1 { margin: 0 0 0.08in; color: #7a1424; font-size: 27pt; font-weight: 650; }
h2 { margin: 0 0 0.12in; color: #7a1424; font-size: 17pt; }
h3 { margin: 0; font-size: 10pt; font-weight: 600; }
p { margin: 0 0 0.14in; }
.subtitle { color: #4d5966; font-size: 14pt; }
.cover { min-height: 6.55in; display: flex; flex-direction: column; }
.rule { width: 100%; height: 3px; margin: 0.14in 0 0.22in; background: #7a1424; }
.callout { margin: 0.12in 0 0.22in; padding: 0.16in 0.20in; border-left: 5px solid #7a1424; background: #f5f0f1; font-size: 11pt; }
.grid { display: grid; grid-template-columns: 1fr 1fr; gap: 0.28in; }
.panel { padding: 0.16in; border: 1px solid #d5d9dc; border-radius: 5px; }
.layout, .configuration { margin: 0; font: 8.2pt/1.35 Consolas, 'Courier New', monospace; white-space: pre-wrap; overflow-wrap: anywhere; }
.compatibility { margin-top: auto; color: #56606a; font-size: 9pt; }
.source-appendix, .notes { break-before: page; page-break-before: always; }
.source { margin-bottom: 0.22in; }
.source-short { break-inside: avoid; }
.topic { margin: 0.18in 0 0.20in; break-inside: avoid; }
.topic h3 { margin-bottom: 0.06in; font-size: 12pt; color: #17202a; }
.topic p { margin-bottom: 0.06in; }
.topic .configuration { padding: 0.10in 0.15in; background: #f4f5f7; border: 1px solid #d5d9dc; }
.references { color: #4d5966; font-size: 9pt; }
a { color: #7a1424; }
.source-header { display: flex; justify-content: space-between; align-items: baseline; padding-bottom: 0.07in; border-bottom: 2px solid #7a1424; break-after: avoid; }
.path { color: #4d5966; font: 9pt Consolas, 'Courier New', monospace; }
.code { margin: 0.12in 0 0; font: 7.8pt/1.25 Consolas, 'Courier New', monospace; white-space: pre-wrap; overflow-wrap: anywhere; tab-size: 2; widows: 4; orphans: 4; }
'@

if ($ModuleName) {
    foreach ($name in $ModuleName) {
        if ($name -notin $modules.Name) {
            throw "Unknown module name: $name. Available modules: $($modules.Name -join ', ')"
        }
    }
    $modules = @($modules | Where-Object { $_.Name -in $ModuleName })
}

foreach ($module in $modules) {
    $isOperatorGuide = $module.ContainsKey('RepositoryFiles')
    $layoutHeading = if ($isOperatorGuide) { 'Repository files' } else { 'Module layout' }
    $layoutText = if ($isOperatorGuide) { $module.RepositoryFiles -join "`n" } else { Get-ModuleLayout -Files $module.Files }
    $layout = ConvertTo-HtmlText $layoutText
    $exampleHeading = if ($module.ExampleHeading) { ConvertTo-HtmlText $module.ExampleHeading } else { 'Configuration' }
    $configuration = ConvertTo-HtmlText $module.Configuration.Trim()
    $sourceFiles = if ($isOperatorGuide) { $module.AppendixFiles } else { $module.Files | ForEach-Object { "modules/custom/$_" } }
    $sourceSections = foreach ($relativeFile in $sourceFiles) {
        $sourcePath = Join-Path $RepositoryRoot $relativeFile
        if (-not (Test-Path -LiteralPath $sourcePath)) {
            throw "Document source file not found: $sourcePath"
        }
        $source = (Get-Content -LiteralPath $sourcePath -Raw).TrimEnd()
        $code = ConvertTo-HtmlText $source
        $sourceClass = if (($source -split "`n").Count -le 34) { 'source source-short' } else { 'source' }
        $label = ConvertTo-HtmlText $relativeFile
        "<section class=`"$sourceClass`"><div class=`"source-header`"><h3>$($module.Name)</h3><span class=`"path`">$label</span></div><pre class=`"code`">$code</pre></section>"
    }
    $sourceAppendix = if ($sourceSections) {
        "<div class=`"source-appendix`">$($sourceSections -join "`n")</div>"
    }

    $notes = if ($module.Notes) {
        $heading = ConvertTo-HtmlText $module.NotesHeading
        $topics = foreach ($topic in $module.Notes) {
            $topicHeading = ConvertTo-HtmlText $topic.Heading
            $topicText = ConvertTo-HtmlText $topic.Text
            $topicCode = if ($topic.Code) {
                "<pre class=`"configuration`">$(ConvertTo-HtmlText $topic.Code.Trim())</pre>"
            }
            "<div class=`"topic`"><h3>$topicHeading</h3><p>$topicText</p>$topicCode</div>"
        }
        $references = foreach ($reference in $module.References) {
            "<a href=`"$(ConvertTo-HtmlText $reference.Url)`">$(ConvertTo-HtmlText $reference.Label)</a>"
        }
        "<section class=`"notes`"><h2>$heading</h2>$($topics -join "`n")<p class=`"references`">$($references -join ' | ')</p></section>"
    }

    $titleText = if ($isOperatorGuide) { $module.Name } else { "Puppet $($module.Name) Module" }
    $title = ConvertTo-HtmlText $titleText
    $platform = if ($module.Platform) { ConvertTo-HtmlText $module.Platform } else { 'RHEL 8 / 9 / 10' }
    $guideType = if ($isOperatorGuide) { 'OpenVox/Puppet operator guide' } else { 'Custom OpenVox/Puppet module documentation' }
    $purpose = ConvertTo-HtmlText $module.Purpose
    $behavior = ConvertTo-HtmlText $module.Behavior
    $html = @"
<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><title>$title - $platform</title><style>$css</style></head>
<body>
<section class="cover">
  <h1>$title</h1>
  <div class="subtitle">$platform - $guideType</div>
  <div class="rule"></div>
  <div class="callout">$purpose</div>
  <div class="grid">
    <div class="panel"><h2>$layoutHeading</h2><pre class="layout">$layout</pre></div>
    <div class="panel"><h2>$exampleHeading</h2><pre class="configuration">$configuration</pre></div>
  </div>
  <div class="callout">$behavior</div>
  <p>Catalog checks verify compilation. Verify host behavior and applicable STIG requirements on a test system before promotion.</p>
  <div class="compatibility">Regenerate from the repository with <strong>tools/generate_custom_module_docs.ps1</strong>.</div>
</section>
$notes
$sourceAppendix
</body>
</html>
"@

    $htmlPath = Join-Path $scratchDirectory ($module.FileName -replace '\.pdf$', '.html')
    $pdfPath = Join-Path $docDirectory $module.FileName
    $stagedPdfPath = Join-Path $scratchDirectory ("$([guid]::NewGuid()).pdf")
    [System.IO.File]::WriteAllText($htmlPath, $html, [System.Text.UTF8Encoding]::new($false))
    $htmlUri = [System.Uri]::new($htmlPath).AbsoluteUri

    $arguments = @(
        '--headless=new',
        '--disable-gpu',
        '--no-pdf-header-footer',
        "--user-data-dir=`"$profileDirectory`"",
        "--print-to-pdf=`"$stagedPdfPath`"",
        $htmlUri
    )
    try {
        $process = Start-Process -FilePath $chrome -ArgumentList $arguments -Wait -PassThru -WindowStyle Hidden
        if ($process.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $stagedPdfPath)) {
            throw "Failed to generate $pdfPath (browser exit code $($process.ExitCode))."
        }
        Copy-Item -LiteralPath $stagedPdfPath -Destination $pdfPath -Force
    } finally {
        if (Test-Path -LiteralPath $stagedPdfPath) {
            Remove-Item -LiteralPath $stagedPdfPath
        }
    }
    Write-Output "Generated $pdfPath"
}
