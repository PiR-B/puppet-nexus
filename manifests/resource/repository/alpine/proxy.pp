# @summary Resource to manage alpine proxy repository
#
# An alpine proxy fetches the packages and the indexes of an Alpine Linux repository and serves the
# cached copies. Nexus signs the indexes it serves with its own RSA key, which the clients trust.
#
# @param proxy_remote_url
#   Alpine repository url like https://dl-cdn.alpinelinux.org/alpine/.
# @param alpine_signing_keypair
#   The RSA private key (PEM armored) Nexus signs the indexes with, as Sensitive (a plain string is
#   refused, which keeps it out of the catalog stored by PuppetDB too). Nexus returns it: Puppet compares
#   it as a secret, never shown, so a new key is sent at the next run.
#   Nexus does not check the key when it is saved: a bad key fails only when Nexus signs an index.
# @param alpine_signing_passphrase
#   The passphrase of the private key, if it has one, as Sensitive. Nexus does not return it: never
#   compared, a new one is sent with the next change of another setting (or of the key).
# @param ensure
#   Define if the resource should be created/present or deleted/absent.
# @param http_client_blocked
#   Block outbound connections on the repository.
# @param http_client_auto_block
#   Auto-block outbound connections on the repository if remote peer is detected as unreachable/unresponsive.
# @param authentication
#   Credentials for the remote repository, if it requires them.
#   The password may be Sensitive: Nexus does not return it, so it is never compared nor shown, and a
#   new one is sent with the next change of another setting. Give the whole hash as Sensitive to keep
#   the password out of the catalog stored by PuppetDB too.
# @param negative_cache_enabled
#   Cache responses for content not present in the proxied repository.
# @param negative_cache_time_to_live
#   How long to cache the fact that a file was not found in the repository (in minutes).
# @param online
#   Enable this repository in nexus repository manager that it can be used.
# @param proxy_content_max_age
#   Max age of content (packages), in minutes.
# @param proxy_metadata_max_age
#   Max age of the repository metadata (indexes), in minutes.
# @param storage_blob_store_name
#   The name of the blobstore inside of nexus repository manager to be used. We suggest to use a own blobstore for each
#   defined repository.
# @param storage_strict_content_type_validation
#   Validate that all content uploaded to this repository is of a MIME type appropriate for the repository format.
# @param cleanup_policy_names
#   Apply a list of cleanup policies to the repository. Nexus refuses a policy that does not exist:
#   the nexus_cleanup_policy resources named here are applied first (see nexus_repository).
# @param routing_rule
#   The name of a routing rule (see nexus_routing_rule) that limits which requests go to the remote.
#   Nexus refuses a rule that does not exist: the nexus_routing_rule named here is applied first.
#
# @example Proxy the Alpine Linux mirrors
#   nexus::resource::repository::alpine::proxy { 'alpine-proxy':
#      proxy_remote_url       => 'https://dl-cdn.alpinelinux.org/alpine/',
#      alpine_signing_keypair => lookup('nexus_alpine_signing_keypair', Sensitive[String[1]]),
#   }
#
define nexus::resource::repository::alpine::proxy (
  Stdlib::HTTPUrl $proxy_remote_url,
  Sensitive[String[1]] $alpine_signing_keypair,
  Optional[Sensitive[String[1]]] $alpine_signing_passphrase = undef,
  Enum['present', 'absent'] $ensure = 'present',
  Boolean $http_client_blocked = false,
  Boolean $http_client_auto_block = true,
  Optional[Variant[Nexus::Authentication, Sensitive[Nexus::Authentication]]] $authentication = undef,
  Boolean $negative_cache_enabled = true,
  Integer $negative_cache_time_to_live = 1440,
  Boolean $online = true,
  Integer[-1] $proxy_content_max_age = 1440,
  Integer[-1] $proxy_metadata_max_age = 1440,
  String[1] $storage_blob_store_name = $title,
  Boolean $storage_strict_content_type_validation = true,
  Array[String[1]] $cleanup_policy_names = [],
  Optional[String[1]] $routing_rule = undef,
) {
  # Nexus does not return the password of the remote: it is sent as a secret, never compared nor shown
  if $authentication {
    $remote_authentication = unwrap($authentication) + { 'password' => undef }
    $remote_secrets = { 'httpClient' => { 'authentication' => { 'password' => unwrap(unwrap($authentication)['password']) } } }
  } else {
    $remote_authentication = undef
    $remote_secrets = {}
  }

  # The signing key is sent as a secret too: Nexus returns the private key, compared but never shown
  $signing = {
    'alpineSigning' => {
      'keypair'    => unwrap($alpine_signing_keypair),
      'passphrase' => unwrap($alpine_signing_passphrase),
    },
  }

  nexus_repository { $title:
    ensure     => $ensure,
    format     => 'alpine',
    type       => 'proxy',
    secrets    => Sensitive($remote_secrets + $signing),
    attributes => {
      'online'          => $online,
      'storage'         => {
        'blobStoreName'               => $storage_blob_store_name,
        'strictContentTypeValidation' => $storage_strict_content_type_validation,
      },
      'cleanup'         => {
        'policyNames' => $cleanup_policy_names,
      },
      'proxy'           => {
        'remoteUrl'      => $proxy_remote_url,
        'contentMaxAge'  => $proxy_content_max_age,
        'metadataMaxAge' => $proxy_metadata_max_age,
      },
      'negativeCache'   => {
        'enabled'    => $negative_cache_enabled,
        'timeToLive' => $negative_cache_time_to_live,
      },
      'httpClient'      => {
        'blocked'        => $http_client_blocked,
        'autoBlock'      => $http_client_auto_block,
        'connection'     => {
          'retries'                 => undef,
          'userAgentSuffix'         => undef,
          'timeout'                 => undef,
          'enableCircularRedirects' => false,
          'enableCookies'           => false,
          'useTrustStore'           => false,
        },
        'authentication' => $remote_authentication,
      },
      'routingRuleName' => $routing_rule,
    },
  }
}
