# @summary Manage the nexus repository manager administrator account
#
# @param username
#   The username of the administrator.
# @param first_name
#   The first name of the administrator.
# @param last_name
#   The last name of the administrator.
# @param email_address
#   The email address of the administrator.
# @param roles
#   The assigned roles of the administrator. It should include 'nx-admin'. Built-in roles only: the
#   other rest api resources, the nexus_role resources included, are applied after the admin user, so
#   a role of the catalog here would make a dependency cycle.
# @param previous_password
#   The password Nexus has, for the run that changes the password: Puppet logs in with it until the
#   admin user has the new one. Without it, a changed password is refused by Nexus and every rest api
#   resource fails. Remove it once the change is applied.
# @param password
#   The password of the administrator. If not given there will be generated a random password.
#
# @example With the defaults
#   include nexus::config::admin
#
class nexus::config::admin (
  String[1] $username = 'admin',
  String[1] $first_name = 'Administrator',
  String[1] $last_name = 'User',
  String[1] $email_address = 'admin@example.org',
  Array[String[1]] $roles = ['nx-admin'],
  Optional[Variant[String[1], Sensitive[String[1]]]] $password = undef,
  Optional[Variant[String[1], Sensitive[String[1]]]] $previous_password = undef,
) {
  # Sensitive, so that it is never shown
  if $password {
    $real_password = Sensitive(unwrap($password))
  } else {
    $real_password = Sensitive(extlib::cache_data('nexus_cache_data', 'admin_password', extlib::random_password(16)))
  }

  nexus_user { $username:
    ensure        => 'present',
    first_name    => $first_name,
    last_name     => $last_name,
    password      => $real_password,
    email_address => $email_address,
    roles         => $roles,
  }
}
