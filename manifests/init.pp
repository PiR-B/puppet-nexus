# @summary
#   Install and configure Sonatype Nexus Repository Manager 3.
#
# @see https://help.sonatype.com/repomanager3/product-information/download/download-archives---repository-manager-3
#
# @param download_folder
#   Destination folder of the downloaded archive.
# @param download_site
#   Download uri which will be appended with filename of the archive to download.
# @param install_root
#   The root filesystem path where the downloaded archive will be extracted to.
# @param work_dir
#   The nexus repository manager working directory which contains the embedded database and local blobstores.
# @param user
#   The operation system user used to start the nexus repository manager service.
# @param group
#   The operation system group used to start the nexus repository manager service.
# @param host
#   The bind address where the nexus repository manager service should bind to.
# @param port
#   The port which the nexus repository manager service should use.
# @param manage_api_resources
#   Set if this module should manage resources which require to be set over the nexus repository manager rest api.
# @param manage_config
#   Set if this module should manage the config file of nexus repository manager.
# @param manage_user
#   Set if this module should manage the creation of the operation system user.
# @param manage_work_dir
#   Set if this module should manage the work directory of the nexus repository manager.
# @param manage_datastore
#   Set nexus.datastore.enabled in nexus.properties (versions before 3.71, where the data store is not
#   the default) and, with the postgresql_* parameters, the connection to a PostgreSQL database (see
#   nexus::config::postgresql_datastore).
# @param purge_installations
#   Set this option if you want old installations of nexus repository manager to get automatically deleted.
# @param purge_default_repositories
#   Set this option if you want to remove the default created maven and nuget repositories.
# @param package_type
#   Select 'src' for Source download & install. 'pkg' will fetch te specified package and version
#   from repos you must provide.
# @param package_ensure
#   The version to install. See https://puppet.com/docs/puppet/7/types/package.html#package-attribute-ensure
# @param download_proxy
#   Proxyserver address which will be used to download the archive file.
# @param version
#   The version to download, install and manage.
# @param java_runtime
#   The Java runtime to be utilized. Relevant only for Nexus versions >= 3.67.0-03 and < 3.71.0.
# @param package_name
#   The name of the package to install. Default 'nexus'
# @param postgresql_username
#   The user Nexus connects to PostgreSQL as. A PostgreSQL data store needs Nexus Pro, or a Community
#   Edition that supports it (3.98.3 was tested).
# @param postgresql_password
#   The password of that user. Give it as Sensitive to keep it out of the catalog PuppetDB stores.
# @param postgresql_jdbcurl
#   The jdbc url of the database, like jdbc:postgresql://<database-host>:<database-port>/nexus (the form
#   escaped as in the file, jdbc\:postgresql\://..., is accepted too).
# @param postgresql_maximum_pool_size
#   The most connections Nexus opens to its database (maximumPoolSize). Unset, the file keeps what it
#   has, and Nexus 3.98 opens 100 (and keeps them open, idle), plus a few outside the pool.
#
# @example A version to install
#   class{ 'nexus':
#     version => '3.37.3-02',
#   }
#
class nexus (
  Stdlib::Absolutepath $download_folder,
  Stdlib::HTTPUrl $download_site,
  Stdlib::Absolutepath $install_root,
  Stdlib::Absolutepath $work_dir,
  String[1] $user,
  String[1] $group,
  Stdlib::Host $host,
  Stdlib::Port $port,
  Boolean $manage_api_resources,
  Boolean $manage_config,
  Boolean $manage_user,
  Boolean $manage_work_dir,
  Boolean $manage_datastore,
  Boolean $purge_installations,
  Boolean $purge_default_repositories,
  Enum['src', 'pkg'] $package_type,
  String $package_ensure,
  Optional[Stdlib::HTTPUrl] $download_proxy = undef,
  Optional[Pattern[/3.\d+.\d+-\d+/]] $version = undef,
  Optional[Enum['java8', 'java11']] $java_runtime = undef,
  Optional[String] $package_name = undef,
  Optional[String[1]] $postgresql_username = undef,
  Optional[Variant[String[1], Sensitive[String[1]]]] $postgresql_password = undef,
  Optional[String[1]] $postgresql_jdbcurl = undef,
  Optional[Integer[1]] $postgresql_maximum_pool_size = undef,
) {
  include stdlib

  if ($version and versioncmp($version, '3.67.0-03') >= 0 and versioncmp($version, '3.71.0') < 0 and ! $java_runtime) {
    fail('You need to define the $java_runtime parameter for nexus version >= 3.67.0-03 and < 3.71.0')
  }

  contain nexus::user
  contain nexus::package

  if $manage_config {
    contain nexus::config

    Class['nexus::package'] -> Class['nexus::config::properties'] ~> Class['nexus::service']
    Class['nexus::package'] -> Class['nexus::config::vmoptions'] ~> Class['nexus::service']
    if $manage_datastore and $postgresql_username and $postgresql_password and $postgresql_jdbcurl {
      Class['nexus::package'] -> Class['nexus::config::postgresql_datastore']
    }
  }

  contain nexus::service

  Class['nexus::user'] -> Class['nexus::package'] ~> Class['nexus::service']

  # The rest api resources wait for Nexus, and for the admin user whose password they log in with
  # when nexus::config manages it. The other users come after their roles (see nexus_user), which
  # come after their privileges and the repositories these name, and after the repositories whose own
  # privileges (nx-repository-view-<format>-<repository>-...) they name. When nexus::config manages the
  # admin user, nexus_secrets_key (which waits for Nexus after a new key restarts it) comes before.
  Class['nexus::service'] -> Nexus_secrets_key <| |>
  if $manage_config and $nexus::manage_api_resources {
    $api_ready = Class['nexus::config::admin']
    Class['nexus::service'] -> Class['nexus::config::admin']
    Class['nexus::config::device'] -> Nexus_secrets_key <| |> -> Class['nexus::config::admin']
    $api_ready -> Nexus_user <| title != $nexus::config::admin::username |>
  } else {
    $api_ready = Class['nexus::service']
    $api_ready -> Nexus_user <| |>
  }

  # A repository is created after the settings and the blobstores; a repository being removed needs
  # only the rest api (like the default repositories, removed in Class['nexus'], which a blobstore or
  # a setting applied after that class must not have to come before). Every repository is removed or
  # changed before a blobstore is removed.
  $api_ready
  -> Nexus_setting <| |>
  -> Nexus_blobstore <| ensure != 'absent' |>
  -> Nexus_repository <| ensure != 'absent' |>
  -> Nexus_blobstore <| ensure == 'absent' |>

  $api_ready
  -> Nexus_repository <| ensure == 'absent' |>
  -> Nexus_blobstore <| ensure == 'absent' |>

  # Newer Nexus versions refuse a private or a loopback address unless nexus::config::ssrf_protection
  # allows it: that setting comes before the other settings (the email one names an smtp host) and
  # before the LDAP servers, capabilities and webhooks, which may name such an address too. The
  # repositories come after every setting.
  Nexus_setting <| title == 'security/ssrf-protection' |>
  -> Nexus_setting <| title != 'security/ssrf-protection' |>
  Nexus_setting <| title == 'security/ssrf-protection' |> -> Nexus_ldap_server <| |>
  Nexus_setting <| title == 'security/ssrf-protection' |> -> Nexus_capability <| |>
  Nexus_setting <| title == 'security/ssrf-protection' |> -> Nexus_repository_webhook <| |>

  $api_ready -> Nexus_capability <| |>
  $api_ready -> Nexus_cleanup_policy <| |>
  $api_ready -> Nexus_content_selector <| |>
  $api_ready -> Nexus_eula <| |>
  $api_ready -> Nexus_ldap_server <| |>
  $api_ready -> Nexus_privilege <| |>
  $api_ready -> Nexus_repository_webhook <| |>
  $api_ready -> Nexus_role <| |>
  $api_ready -> Nexus_routing_rule <| |>
  $api_ready -> Nexus_task <| |>
  $api_ready -> Nexus_telemetry_acknowledgement <| |>
  $api_ready -> Nexus_truststore_certificate <| |>
}
