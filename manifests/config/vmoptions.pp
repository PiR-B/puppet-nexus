# @summary Manage the memory of the Java virtual machine of nexus repository manager
#
# Sets the heap and the direct memory in the nexus.vmoptions file of the installation; a change
# restarts Nexus (the next rest api resources of the run wait for it to answer again). Each option is
# managed only when it is given. nexus::config includes this class.
#
# @param heap_min
#   The initial heap (-Xms), like 2703m or 4g. Sonatype advises the same value as heap_max.
# @param heap_max
#   The largest heap (-Xmx), like 2703m or 4g.
# @param max_direct_memory
#   The largest direct memory (-XX:MaxDirectMemorySize), like 2703m.
# @param file
#   The nexus.vmoptions file: by default the one of the installation (see nexus::package_type).
#
# @example In Hiera
#   nexus::config::vmoptions::heap_min: '4g'
#   nexus::config::vmoptions::heap_max: '4g'
#
class nexus::config::vmoptions (
  Optional[Pattern[/\A[1-9][0-9]*[kKmMgG]\z/]] $heap_min = undef,
  Optional[Pattern[/\A[1-9][0-9]*[kKmMgG]\z/]] $heap_max = undef,
  Optional[Pattern[/\A[1-9][0-9]*[kKmMgG]\z/]] $max_direct_memory = undef,
  Optional[Stdlib::Absolutepath] $file = undef,
) {
  $options = {
    '-Xms'                     => $heap_min,
    '-Xmx'                     => $heap_max,
    '-XX:MaxDirectMemorySize=' => $max_direct_memory,
  }.filter |$option, $value| { $value != undef }

  unless $options.empty {
    $vmoptions = pick($file, "${nexus::package::install_dir}/bin/nexus.vmoptions")

    $options.each |$option, $value| {
      file_line { "nexus-vmoptions ${option}":
        path  => $vmoptions,
        match => "^${option}",
        line  => "${option}${value}",
      }
    }
  }
}
