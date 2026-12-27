# Register one final catalog check for package availability and unit activation.
class stigs::policy {
  stigs::register_policy_check(
    Hash[String[1], Stigs::FeatureState],
    {
      'auditd.service'            => ['audit'],
      'autofs.service'            => ['autofs'],
      'chronyd.service'           => ['chrony'],
      'dnsmasq.service'           => ['dnsmasq'],
      'fapolicyd.service'         => ['fapolicyd'],
      'firewalld.service'         => ['firewalld', 'firewalld.noarch'],
      'kdump.service'             => ['kexec-tools'],
      'pcscd.service'             => ['pcsc-lite'],
      'pcscd.socket'              => ['pcsc-lite'],
      'rngd.service'              => ['rng-tools'],
      'rsyslog.service'           => ['rsyslog'],
      'sshd.service'              => ['openssh-server', 'openssh-server.x86_64'],
      'systemd-journald.service'  => ['systemd'],
      'usbguard.service'          => ['usbguard'],
    },
    { 'pcscd.socket' => 'pcscd.service' },
  )
}
