# @summary Resource to manage alpine group repository
#
# An alpine group serves the packages of its member repositories under one url, like a hosted
# repository for packages built in house and a proxy of the Alpine Linux mirrors. Nexus signs the
# indexes of the group with its own RSA key.
#
# @param repositories
#   The member repositories, in the order Nexus looks for a package in them. Nexus refuses a member
#   that does not exist: the members in the catalog are applied first.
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
# @param online
#   Enable this repository in nexus repository manager that it can be used.
# @param storage_blob_store_name
#   The name of the blobstore inside of nexus repository manager to be used. We suggest to use a own blobstore for each
#   defined repository.
# @param storage_strict_content_type_validation
#   Validate that all content uploaded to this repository is of a MIME type appropriate for the repository format.
#
# @example Packages built in house and the Alpine Linux mirrors under one url
#   nexus::resource::repository::alpine::group { 'alpine':
#     repositories           => ['alpine-hosted', 'alpine-proxy'],
#     alpine_signing_keypair => lookup('nexus_alpine_signing_keypair', Sensitive[String[1]]),
#   }
#
define nexus::resource::repository::alpine::group (
  Array[String[1], 1] $repositories,
  Sensitive[String[1]] $alpine_signing_keypair,
  Optional[Sensitive[String[1]]] $alpine_signing_passphrase = undef,
  Enum['present', 'absent'] $ensure = 'present',
  Boolean $online = true,
  String[1] $storage_blob_store_name = $title,
  Boolean $storage_strict_content_type_validation = true,
) {
  # The signing key is sent as a secret: Nexus returns the private key, compared but never shown
  $signing = {
    'alpineSigning' => {
      'keypair'    => unwrap($alpine_signing_keypair),
      'passphrase' => unwrap($alpine_signing_passphrase),
    },
  }

  nexus_repository { $title:
    ensure     => $ensure,
    format     => 'alpine',
    type       => 'group',
    secrets    => Sensitive($signing),
    attributes => {
      'online'  => $online,
      'storage' => {
        'blobStoreName'               => $storage_blob_store_name,
        'strictContentTypeValidation' => $storage_strict_content_type_validation,
      },
      'group'   => {
        'memberNames' => $repositories,
      },
    },
  }
}
