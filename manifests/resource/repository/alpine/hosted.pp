# @summary Resource to manage alpine hosted repository
#
# An alpine hosted repository holds the packages uploaded to it. With a signing key, Nexus signs the
# indexes it builds for them.
#
# @param alpine_signing_keypair
#   The RSA private key (PEM armored) Nexus signs the indexes with, if any, as Sensitive (a plain
#   string is refused, which keeps it out of the catalog stored by PuppetDB too). Nexus returns it:
#   Puppet compares it as a secret, never shown, so a new key is sent at the next run, and a key Nexus
#   holds is removed when none is given.
#   Nexus does not check the key when it is saved: a bad key fails only when Nexus signs an index.
# @param alpine_signing_passphrase
#   The passphrase of the private key, if it has one, as Sensitive. Nexus does not return it: never
#   compared, a new one is sent with the next change of another setting (or of the key).
# @param ensure
#   Define if the resource should be created/present or deleted/absent.
# @param online
#   Enable this repository in nexus repository manager that it can be used.
# @param storage_blob_store_name
#   The name of the blobstore inside of nexus repository manager to be used. We suggest to use a own blobstore for each
#   defined repository.
# @param storage_strict_content_type_validation
#   Validate that all content uploaded to this repository is of a MIME type appropriate for the repository format.
# @param storage_write_policy
#   Controls if deployments of and updates to artifacts are allowed.
# @param component_proprietary_components
#   Components in this repository count as proprietary for namespace conflict attacks (requires Sonatype Nexus Firewall).
# @param cleanup_policy_names
#   Apply a list of cleanup policies to the repository. Nexus refuses a policy that does not exist:
#   the nexus_cleanup_policy resources named here are applied first (see nexus_repository).
#
# @example A hosted repository for packages built in house, signed with an RSA key
#   # The key in Hiera, encrypted (eyaml), with lookup_options convert_to: Sensitive
#   nexus::resource::repository::alpine::hosted { 'alpine-hosted':
#      alpine_signing_keypair => lookup('nexus_alpine_signing_keypair', Sensitive[String[1]]),
#   }
#
define nexus::resource::repository::alpine::hosted (
  Optional[Sensitive[String[1]]] $alpine_signing_keypair = undef,
  Optional[Sensitive[String[1]]] $alpine_signing_passphrase = undef,
  Enum['present', 'absent'] $ensure = 'present',
  Boolean $online = true,
  String[1] $storage_blob_store_name = $title,
  Boolean $storage_strict_content_type_validation = true,
  Enum['allow', 'allow_once', 'deny', 'ALLOW', 'ALLOW_ONCE', 'DENY'] $storage_write_policy = 'ALLOW_ONCE',
  Boolean $component_proprietary_components = true,
  Array[String[1]] $cleanup_policy_names = [],
) {
  if $alpine_signing_passphrase and !$alpine_signing_keypair {
    fail("nexus::resource::repository::alpine::hosted[${title}]: alpine_signing_passphrase is given without alpine_signing_keypair")
  }

  # The signing key is sent as a secret: Nexus returns the private key, compared but never shown.
  # Without a key, the secret still says so, which removes a key Nexus holds.
  $signing = $alpine_signing_keypair ? {
    undef   => undef,
    default => {
      'keypair'    => unwrap($alpine_signing_keypair),
      'passphrase' => unwrap($alpine_signing_passphrase),
    },
  }

  nexus_repository { $title:
    ensure     => $ensure,
    format     => 'alpine',
    type       => 'hosted',
    secrets    => Sensitive({ 'alpineSigning' => $signing }),
    attributes => {
      'online'    => $online,
      'storage'   => {
        'blobStoreName'               => $storage_blob_store_name,
        'strictContentTypeValidation' => $storage_strict_content_type_validation,
        'writePolicy'                 => upcase($storage_write_policy),
      },
      'cleanup'   => {
        'policyNames' => $cleanup_policy_names,
      },
      'component' => {
        'proprietaryComponents' => $component_proprietary_components,
      },
    },
  }
}
