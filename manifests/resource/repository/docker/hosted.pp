# @summary Resource to manage docker hosted repository
#
# @param ensure
#   Define if the resource should be created/present or deleted/absent.
# @param online
#   Allow incoming requests to this repository.
# @param storage_blob_store_name
#   The name of the blobstore inside of nexus repository manager to be used. We suggest to use a own blobstore for each
#   defined repository.
# @param storage_strict_content_type_validation
#   Validate that all content uploaded to this repository is of a MIME type appropriate for the repository format.
# @param storage_write_policy
#   Controls if deployments of and updates to artifacts are allowed.
# @param storage_latest_policy
#   Allow redeploying the 'latest' tag while the write policy applies to every other tag.
#   Not managed when undef.
# @param component_proprietary_components
#   Components in this repository count as proprietary for namespace conflict attacks (requires Sonatype Nexus Firewall).
# @param docker_v1_enabled
#   Allow clients to use the V1 API to interact with this repository.
# @param docker_force_basic_auth
#   Allow anonymous docker pull ( Docker Bearer Token Realm required ).
# @param docker_http_port
#   Create an HTTP connector at specified port. Normally used if the server is behind a secure proxy.
# @param docker_https_port
#   Create an HTTPS connector at specified port. Normally used if the server is configured for https.
# @param docker_subdomain
#   Use the following subdomain to make push and pull requests for this repository.
# @param docker_path_enabled
#   Allow clients to reach this repository through path based routing (/repository/<name>/).
#   Nexus refuses it together with docker_http_port, docker_https_port or docker_subdomain.
#   Not managed when undef.
# @param cleanup_policy_names
#   Apply a list of cleanup policies to the repository. Nexus refuses a policy that does not exist:
#   the nexus_cleanup_policy resources named here are applied first (see nexus_repository).
#
# @example A hosted repository
#   nexus::resource::repository::docker::hosted { 'docker-hosted':
#   }
#
define nexus::resource::repository::docker::hosted (
  Enum['present', 'absent'] $ensure = 'present',
  Boolean $online = true,
  String[1] $storage_blob_store_name = $title,
  Boolean $storage_strict_content_type_validation = true,
  Enum['ALLOW','ALLOW_ONCE','DENY'] $storage_write_policy = 'ALLOW_ONCE',
  Optional[Boolean] $storage_latest_policy = undef,
  Boolean $component_proprietary_components = true,
  Boolean $docker_v1_enabled = false,
  Boolean $docker_force_basic_auth = true,
  Optional[Stdlib::Port] $docker_http_port = undef,
  Optional[Stdlib::Port] $docker_https_port = undef,
  Optional[Stdlib::Fqdn] $docker_subdomain = undef,
  Optional[Boolean] $docker_path_enabled = undef,
  Array[String[1]] $cleanup_policy_names = [],
) {
  if $docker_path_enabled and ($docker_http_port or $docker_https_port or $docker_subdomain) {
    fail("${title}: docker_path_enabled cannot be combined with docker_http_port, docker_https_port or docker_subdomain")
  }

  # Not sent when undef, so Nexus keeps its own value
  $path_enabled = $docker_path_enabled ? { undef => {}, default => { 'pathEnabled' => $docker_path_enabled } }
  $latest_policy = $storage_latest_policy ? { undef => {}, default => { 'latestPolicy' => $storage_latest_policy } }

  nexus_repository { $title:
    ensure     => $ensure,
    format     => 'docker',
    type       => 'hosted',
    attributes => {
      'online'    => $online,
      'storage'   => {
        'blobStoreName'               => $storage_blob_store_name,
        'strictContentTypeValidation' => $storage_strict_content_type_validation,
        'writePolicy'                 => $storage_write_policy,
      } + $latest_policy,
      'cleanup'   => {
        'policyNames' => $cleanup_policy_names,
      },
      'component' => {
        'proprietaryComponents' => $component_proprietary_components,
      },
      'docker'    => {
        'v1Enabled'      => $docker_v1_enabled,
        'forceBasicAuth' => $docker_force_basic_auth,
        'httpPort'       => $docker_http_port,
        'httpsPort'      => $docker_https_port,
        'subdomain'      => $docker_subdomain,
      } + $path_enabled,
    },
  }
}
