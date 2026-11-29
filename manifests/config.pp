# @summary
#   Configure nexus repository manager
#
# @api private
#
class nexus::config {
  assert_private()

  contain nexus::config::properties
  contain nexus::config::vmoptions

  if $nexus::manage_datastore and $nexus::postgresql_username and $nexus::postgresql_password and $nexus::postgresql_jdbcurl {
    contain nexus::config::postgresql_datastore
  }

  if $nexus::manage_api_resources {
    contain nexus::config::admin
    contain nexus::config::eula
    contain nexus::config::telemetry
    contain nexus::config::base_url
    contain nexus::config::device
    contain nexus::config::anonymous
    contain nexus::config::realms
    contain nexus::config::email

    if $nexus::purge_default_repositories {
      contain nexus::config::default_repositories
    }

    # anonymous last: the user it gives roles to comes after these roles, which can come after
    # repositories, which come after every nexus_setting (realms and email included)
    Class['nexus::config::device']
    -> Class['nexus::config::admin']
    -> Class['nexus::config::eula']
    -> Class['nexus::config::telemetry']
    -> Class['nexus::config::base_url']
    -> Class['nexus::config::realms']
    -> Class['nexus::config::email']
    -> Class['nexus::config::anonymous']
  }
}
