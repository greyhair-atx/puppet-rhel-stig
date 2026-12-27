# DISA STIG vulnerability IDs implemented by this class:
# RHEL 8:
#   V-230274, V-230369
# RHEL 9:
#   V-258122, V-258123, V-258133
# RHEL 10:
#   V-281324, V-281325, V-281331
class stigs::sssd {
  if $facts['os']['release']['major'] !~ /^(8|9|10)$/ {
    fail('stigs::sssd supports RHEL major versions 8, 9, and 10 only')
  }

  # In the Centrify deployment, the files supply STIG settings for inspection.
  # Preserve the main file on hosts where SSSD is in use.
  $validate_evidence = @(VALIDATE/L)
    /bin/sh -c '
      if ! [ -s "$1" ]; then exit 1; fi
      if /usr/bin/systemctl is-active --quiet sssd.service; then
        echo "Preserving /etc/sssd/sssd.conf while SSSD is active" >&2
        exit 1
      fi
      if ! [ -e /etc/sssd/sssd.conf ]; then exit 0; fi
      /usr/bin/grep -Eqi "^[[:space:]]*(\[(domain|application)/|domains[[:space:]]*=[[:space:]]*[^#;[:space:]])" /etc/sssd/sssd.conf
      case $? in
        0) echo "Preserving existing SSSD domain settings in /etc/sssd/sssd.conf" >&2; exit 1 ;;
        1) exit 0 ;;
        *) exit 1 ;;
      esac
    ' validate-sssd-evidence "%"
    | VALIDATE

  file { 'stig directory /etc/sssd':
    ensure => directory,
    path   => '/etc/sssd',
  }
  file { 'stig directory /etc/sssd/conf.d':
    ensure => directory,
    path   => '/etc/sssd/conf.d',
  }
  file { 'stig /etc/sssd/conf.d/certificate_verification.conf':
    ensure       => file,
    path         => '/etc/sssd/conf.d/certificate_verification.conf',
    owner        => 'root',
    group        => 'root',
    mode         => '0600',
    source       => stigs::source_candidates('puppet:///modules/stigs/sssd/conf.d/certificate_verification.conf'),
    sourceselect => 'first',
  }
  file { 'stig /etc/sssd/sssd.conf':
    ensure       => file,
    path         => '/etc/sssd/sssd.conf',
    owner        => 'root',
    group        => 'root',
    mode         => '0600',
    source       => stigs::source_candidates('puppet:///modules/stigs/sssd/sssd.conf'),
    sourceselect => 'first',
    validate_cmd => $validate_evidence,
  }
}
