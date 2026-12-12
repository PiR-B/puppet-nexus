# @summary Manage the connection of nexus to its PostgreSQL database
#
# Nexus reads the connection of its data store from `<work_dir>/etc/fabric/nexus-store.properties`
# and writes the file again at every start, in a form of its own and with the mode 0664 (3.98): the
# file is compared by its values (see nexus_store_properties), and a change of the connection or of
# the size of its pool, only, restarts Nexus. The directory is reachable by the user of Nexus only, and the file is set back to
# 0600 at the next run (a change that restarts nothing). The password stays out of the catalog
# PuppetDB stores when it is given as Sensitive.
#
# The file earlier versions of this module wrote in the version directory, which Nexus does not
# read, is removed.
#
# @api private
#
class nexus::config::postgresql_datastore {
  assert_private()

  $fabric_directory = "${nexus::work_dir}/etc/fabric"
  $store_file = "${fabric_directory}/nexus-store.properties"

  file { $fabric_directory:
    ensure => directory,
    owner  => $nexus::user,
    group  => $nexus::group,
    mode   => '0700',
  }

  file { $store_file:
    ensure => file,
    owner  => $nexus::user,
    group  => $nexus::group,
    mode   => '0600',
    backup => false,
  }

  $pool = $nexus::postgresql_maximum_pool_size ? {
    undef   => {},
    default => { 'maximumPoolSize' => String($nexus::postgresql_maximum_pool_size) },
  }

  nexus_store_properties { $store_file:
    properties => {
      'name'     => 'nexus',
      'type'     => 'jdbc',
      'jdbcUrl'  => $nexus::postgresql_jdbcurl,
      'username' => $nexus::postgresql_username,
    } + $pool,
    password   => $nexus::postgresql_password,
    require    => File[$store_file],
    notify     => Class['nexus::service'],
  }

  if $nexus::version {
    file { "${nexus::install_root}/nexus-${nexus::version}/etc/fabric/nexus-store.properties":
      ensure => absent,
      backup => false,
    }
  }
}
