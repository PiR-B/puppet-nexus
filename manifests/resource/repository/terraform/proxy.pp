# @summary Resource to manage terraform proxy repository
#
# A terraform proxy fetches the Terraform providers and modules of a registry, like the public
# Terraform registry, and serves the cached copies.
#
# The rest api of Nexus 3.98 takes terraform.requireAuthentication for a proxy but keeps it false:
# it is not a parameter here (the terraform group takes it).
#
# @param proxy_remote_url
#   Terraform registry url like https://registry.terraform.io/.
# @param ensure
#   Define if the resource should be created/present or deleted/absent.
# @param http_client_blocked
#   Block outbound connections on the repository.
# @param http_client_auto_block
#   Auto-block outbound connections on the repository if remote peer is detected as unreachable/unresponsive.
# @param authentication
#   Credentials for the remote registry, if it requires them (a username and a password, or ntlm).
#   The password may be Sensitive: Nexus does not return it, so it is never compared nor shown, and a
#   new one is sent with the next change of another setting. Give the whole hash as Sensitive to keep
#   the password out of the catalog stored by PuppetDB too.
# @param authentication_bearer_token
#   A bearer token for the remote registry, instead of authentication, as Sensitive (a plain string is
#   refused). Nexus does not return it: never compared nor shown, a new one is sent with the next
#   change of another setting.
# @param authentication_preemptive
#   Send the credentials (authentication or authentication_bearer_token) with the first request,
#   without waiting for the remote to ask for them. Left out, Puppet neither sends nor compares it
#   (Nexus keeps false on a new repository).
# @param negative_cache_enabled
#   Cache responses for content not present in the proxied repository.
# @param negative_cache_time_to_live
#   How long to cache the fact that a file was not found in the repository (in minutes).
# @param online
#   Enable this repository in nexus repository manager that it can be used.
# @param proxy_content_max_age
#   Max age of content (providers and modules), in minutes.
# @param proxy_metadata_max_age
#   Max age of the repository metadata, in minutes.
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
# @example Proxy the public Terraform registry
#   nexus::resource::repository::terraform::proxy { 'terraform-registry':
#      proxy_remote_url => 'https://registry.terraform.io/',
#   }
#
# @example Proxy a private registry that takes a bearer token, sent with the first request
#   nexus::resource::repository::terraform::proxy { 'terraform-private':
#      proxy_remote_url            => 'https://registry.example.com/',
#      authentication_bearer_token => Sensitive('the token'),
#      authentication_preemptive   => true,
#   }
#
define nexus::resource::repository::terraform::proxy (
  Stdlib::HTTPUrl $proxy_remote_url,
  Enum['present', 'absent'] $ensure = 'present',
  Boolean $http_client_blocked = false,
  Boolean $http_client_auto_block = true,
  Optional[Variant[Nexus::Authentication, Sensitive[Nexus::Authentication]]] $authentication = undef,
  Optional[Sensitive[String[1]]] $authentication_bearer_token = undef,
  Optional[Boolean] $authentication_preemptive = undef,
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
  if $authentication and $authentication_bearer_token {
    fail("nexus::resource::repository::terraform::proxy[${title}]: authentication and authentication_bearer_token are both given")
  }
  if $authentication_preemptive =~ Boolean and !$authentication and !$authentication_bearer_token {
    fail("nexus::resource::repository::terraform::proxy[${title}]: authentication_preemptive is given without credentials")
  }

  # Sent (and compared) only when given: the payload of a manifest without it does not change
  $preemptive = $authentication_preemptive ? {
    Boolean => { 'preemptive' => $authentication_preemptive },
    default => {},
  }

  # Nexus does not return the password nor the bearer token of the remote: they are sent as secrets,
  # never compared nor shown
  if $authentication {
    $remote_authentication = unwrap($authentication) + { 'password' => undef } + $preemptive
    $secrets = Sensitive({ 'httpClient' => { 'authentication' => { 'password' => unwrap(unwrap($authentication)['password']) } } })
  } elsif $authentication_bearer_token {
    $remote_authentication = { 'type' => 'bearerToken' } + $preemptive
    $secrets = Sensitive({ 'httpClient' => { 'authentication' => { 'bearerToken' => unwrap($authentication_bearer_token) } } })
  } else {
    $remote_authentication = undef
    $secrets = undef
  }

  nexus_repository { $title:
    ensure     => $ensure,
    format     => 'terraform',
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
    },
  }
}
