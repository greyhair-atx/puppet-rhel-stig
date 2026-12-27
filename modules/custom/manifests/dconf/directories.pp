# Shared dconf directories used by the STIG and graphical custom classes.
class custom::dconf::directories {
  file { 'custom dconf directory':
    ensure => directory,
    path   => '/etc/dconf',
  }

  file { 'custom dconf database directory':
    ensure => directory,
    path   => '/etc/dconf/db',
  }

  file { 'custom local dconf directory':
    ensure => directory,
    path   => '/etc/dconf/db/local.d',
  }

  file { 'custom local dconf locks directory':
    ensure => directory,
    path   => '/etc/dconf/db/local.d/locks',
  }
}
