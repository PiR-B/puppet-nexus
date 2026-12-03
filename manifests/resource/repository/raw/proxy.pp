# @summary Resource to manage raw proxy repository
#
# A raw proxy fetches a file from the remote on its first download and serves the cached copy after
# that: the release files of a project, for example, without uploading them to a hosted repository.
#
# @param proxy_remote_url
#   The url of the remote, like https://github.com. A file is then downloaded at the same path
#   below the url of the repository.
# @param ensure
#   Define if the resource should be created/present or deleted/absent.
# @param http_client_blocked
#   Block outbound connections on the repository.
# @param http_client_auto_block
#   Auto-block outbound connections on the repository if remote peer is detected as unreachable/unresponsive.
# @param authentication
#   Credentials for the remote, if it requires them.
#   The password may be Sensitive: Nexus does not return it, so it is never shown, and it is sent
#   again when it differs from the one last sent (see the README, Passwords). Give the whole hash as Sensitive to keep
#   the password out of the catalog stored by PuppetDB too.
# @param negative_cache_enabled
#   Cache responses for content not present in the proxied repository.
# @param negative_cache_time_to_live
#   How long to cache the fact that a file was not found in the repository (in minutes).
# @param online
#   Enable this repository in nexus repository manager that it can be used.
# @param proxy_content_max_age
#   How long to cache a file before checking the remote again (in minutes); -1 to never check again,
#   for files that never change once published.
# @param proxy_metadata_max_age
#   How long to cache the metadata before checking the remote again (in minutes).
# @param storage_blob_store_name
#   The name of the blobstore inside of nexus repository manager to be used. We suggest to use a own blobstore for each
#   defined repository.
# @param storage_strict_content_type_validation
#   Validate that all content uploaded to this repository is of a MIME type appropriate for the repository format.
# @param content_disposition
#   Whether a browser shows a file (INLINE) or downloads it (ATTACHMENT).
# @param cleanup_policy_names
#   Apply a list of cleanup policies to the repository. Nexus refuses a policy that does not exist:
#   the nexus_cleanup_policy resources named here are applied first (see nexus_repository).
# @param routing_rule
#   The name of a routing rule (see nexus_routing_rule) that limits which requests go to the remote.
#   Nexus refuses a rule that does not exist: the nexus_routing_rule named here is applied first.
#
# @example Release files of projects hosted on GitHub
#   nexus::resource::repository::raw::proxy { 'github-releases':
#      proxy_remote_url      => 'https://github.com',
#      proxy_content_max_age => -1,
#   }
#
#   # https://nexus.example.com/repository/github-releases/<owner>/<project>/releases/download/<tag>/<file>
#
define nexus::resource::repository::raw::proxy (
  Stdlib::HTTPUrl $proxy_remote_url,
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
  Enum['INLINE', 'ATTACHMENT'] $content_disposition = 'ATTACHMENT',
  Array[String[1]] $cleanup_policy_names = [],
  Optional[String[1]] $routing_rule = undef,
) {
  # Nexus does not return the password of the remote: it is sent as a secret, never shown
  if $authentication {
    $remote_authentication = unwrap($authentication) + { 'password' => undef }
    $secrets = Sensitive({ 'httpClient' => { 'authentication' => { 'password' => unwrap(unwrap($authentication)['password']) } } })
  } else {
    $remote_authentication = undef
    $secrets = undef
  }

  nexus_repository { $title:
    ensure     => $ensure,
    format     => 'raw',
    type       => 'proxy',
    secrets    => $secrets,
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
      'raw'             => {
        'contentDisposition' => $content_disposition,
      },
    },
  }
}
