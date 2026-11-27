# @summary
#   Manage the device of the rest api of nexus repository manager
#
# The providers reach the rest api through a device of puppetlabs/device_manager. Its credentials
# file is written here, Sensitive, never shown and readable by its owner only, and device_manager
# is given its url: the admin password then stays out of the catalog PuppetDB stores, provided it
# is given as Sensitive (see nexus::config::admin).
#
# @api private
#
class nexus::config::device {
  assert_private()

  if extlib::has_module('puppetlabs/device_manager') {
    include device_manager::conf

    $credentials_file = "${device_manager::conf::devices_directory}/localhost_nexus_rest_api.conf"
    # The previous admin password, for the run that changes it (see nexus::config::admin)
    $previous = $nexus::config::admin::previous_password ? {
      undef   => {},
      default => { previous_password => unwrap($nexus::config::admin::previous_password) },
    }
    $credentials = {
      address     => $nexus::host,
      port        => $nexus::port,
      username    => $nexus::config::admin::username,
      password    => unwrap($nexus::config::admin::real_password),
      tmp_pw_file => "${nexus::work_dir}/admin.password",
    } + $previous

    file { $credentials_file:
      ensure    => file,
      mode      => '0600',
      content   => Sensitive(nexus::to_json($credentials)),
      show_diff => false,
      backup    => false,
    }

    device_manager { 'localhost_nexus_rest_api':
      type    => 'nexus_rest_api',
      url     => "file://${credentials_file}",
      require => File[$credentials_file],
    }

    # The device configuration is read once per run, at the first rest api read: write it before
    Concat[$device_manager::conf::device_conf_file] -> Class['nexus::config::admin']
    Concat[$device_manager::conf::device_conf_file] -> Nexus_secrets_key <| |>
  } else {
    fail('The nexus module requires puppetlabs/device_manager module for all rest api based operations.')
  }
}
