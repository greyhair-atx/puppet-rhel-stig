# Reuse a package resource when all requesting classes agree on its state.
function custom::ensure_package(String[1] $name, Enum['installed', 'absent'] $ensure) {
  $package = Package[$name]
  if defined($package) {
    $declared_ensure = $package['ensure']
    if $declared_ensure != $ensure and !($declared_ensure == 'present' and $ensure == 'installed') {
      fail("Conflicting package states for '${name}': '${declared_ensure}' and '${ensure}'")
    }
  } else {
    package { $name:
      ensure => $ensure,
    }
  }
  $package
}
