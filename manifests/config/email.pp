# @summary Manage the nexus repository manager email settings
#
# @param enabled
#   Enable to let nexus repository manager send emails.
# @param host
#   The smtp host to connect to. Newer Nexus versions refuse a host on a private or loopback address
#   unless it is allowed in nexus::config::ssrf_protection.
# @param port
#   The port to connect to send emails.
# @param username
#   The username to connect to the smtp server.
# @param password
#   The password to connect to the smtp server. Nexus does not return it: it is never shown, and it
#   is sent again when it differs from the one last sent. Give it as Sensitive to keep
#   it out of the catalog PuppetDB stores.
# @param from_address
#   The email address used to set as From-Header.
# @param subject_prefix
#   Prefix which will be added to all emails.
# @param start_tls_enabled
#  Enable STARTTLS support for insecure connections.
# @param start_tls_required
#   Require STARTTLS support.
# @param ssl_on_connect_enabled
#   Enable SSL/TLS encryption upon connection.
# @param ssl_server_identity_check_enabled
#   Enable server identity check.
# @param nexus_trust_store_enabled
#   Use certificates stored in the Nexus truststore to connect to external systems.
#
# @example With the defaults
#   include nexus::config::email
#
class nexus::config::email (
  Boolean $enabled = false,
  Stdlib::Host $host = 'localhost',
  Stdlib::Port $port = 25,
  String $username = '', # lint:ignore:params_empty_string_assignment
  Optional[Variant[String[1], Sensitive[String[1]]]] $password = undef,
  String[1] $from_address = 'nexus@example.org',
  Optional[String[1]] $subject_prefix = undef,
  Boolean $start_tls_enabled = false,
  Boolean $start_tls_required = false,
  Boolean $ssl_on_connect_enabled = false,
  Boolean $ssl_server_identity_check_enabled = false,
  Boolean $nexus_trust_store_enabled = false,
) {
  # Nexus returns no password, and an empty user name as null
  $secrets = $password ? {
    undef   => undef,
    default => Sensitive({ 'password' => unwrap($password) }),
  }
  $real_username = $username ? {
    ''      => undef,
    default => $username,
  }

  nexus_setting { 'email':
    secrets    => $secrets,
    attributes => {
      'enabled'                       => $enabled,
      'host'                          => $host,
      'port'                          => $port,
      'username'                      => $real_username,
      'password'                      => undef, # sent from secrets, returned as null
      'fromAddress'                   => $from_address,
      'subjectPrefix'                 => $subject_prefix,
      'startTlsEnabled'               => $start_tls_enabled,
      'startTlsRequired'              => $start_tls_required,
      'sslOnConnectEnabled'           => $ssl_on_connect_enabled,
      'sslServerIdentityCheckEnabled' => $ssl_server_identity_check_enabled,
      'nexusTrustStoreEnabled'        => $nexus_trust_store_enabled,
    },
  }
}
