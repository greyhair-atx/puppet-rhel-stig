# @summary
#   Creates the GDM dconf directories and refresh command used by this module.
class custom::dconf {
  include custom::dconf::directories

  file { 'custom gdm dconf directory':
    ensure => directory,
    path   => '/etc/dconf/db/gdm.d',
  }

  file { 'custom gdm dconf locks directory':
    ensure => directory,
    path   => '/etc/dconf/db/gdm.d/locks',
  }

  exec { 'update custom dconf databases':
    command     => '/usr/bin/dconf update',
    refreshonly => true,
    require     => [
      File['custom gdm dconf directory'],
      File['custom gdm dconf locks directory'],
      File['custom local dconf directory'],
      File['custom local dconf locks directory'],
    ],
  }
}
