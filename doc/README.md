# OpenVox and Puppet manuals

## STIG operator guides

| Guide | Use it for |
| --- | --- |
| [Package and service policy](Puppet_STIG_Package_Service_Policy_RHEL8-10.pdf) | Choose the Hiera scope, diagnose compiler conflicts, and understand the RHEL 9 and 10 PC/SC removal example. |
| [Firewalld drop zone](Puppet_STIG_Firewalld_Drop_Zone_RHEL9-10.pdf) | Review the managed SSH and ICMP rules, override the zone source, and verify management access. |
| [Authentication and configuration validation](Puppet_STIG_Authentication_Validation_RHEL8-10.pdf) | Review PAM ownership, Centrify integration, SSSD evidence, and the first-run SSH, rsyslog, and sudoers checks. |

## Custom module guides

| Desktop | Host management | Networking and agent runs |
| --- | --- | --- |
| [Branding](Puppet_Branding_RHEL8-10.pdf) | [LVM resize](Puppet_LVM_Resize_RHEL8-10.pdf) | [Agent timer](Puppet_Agent_Timer_RHEL8-10.pdf) |
| [Classification banner](Puppet_Classification_Banner_RHEL8-10.pdf) | [RPM installation](Puppet_RPM_Install_RHEL8-10.pdf) | [Controlled hosts](Puppet_Hosts_RHEL8-10.pdf) |
| [Dconf support](Puppet_Dconf_RHEL8-10.pdf) | [SELinux booleans](Puppet_SELinux_Boolean_RHEL8-10.pdf) | [Dnsmasq](Puppet_Dnsmasq_RHEL8-10.pdf) |
| | [Log rotation](Puppet_Logrotate_RHEL8-10.pdf) | [DNS resolver](Puppet_Resolver_RHEL8-10.pdf) |

The [deployment guide](../DEPLOYMENT.md), [Hiera guide](../HIERA.md), and
[network override guide](../NETWORK_OVERRIDES.md) cover the environment setup
used by these manuals.

## Regenerate the PDFs

From the repository root on Windows with Chrome or Edge installed, run the
generator with no arguments for all guides or select manuals by name.

```powershell
.\tools\generate_custom_module_docs.ps1
.\tools\generate_custom_module_docs.ps1 -ModuleName @(
    'STIG Package and Service Policy',
    'STIG Firewalld Drop Zone',
    'STIG Authentication and Configuration Validation'
)
```
