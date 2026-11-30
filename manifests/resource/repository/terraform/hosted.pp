# @summary Resource to manage terraform hosted repository
#
# A terraform hosted repository is a private registry for the Terraform providers and modules
# uploaded to it. Nexus signs the providers it serves with a PGP key, which Terraform checks.
#
# @param terraform_signing_keypair
#   The PGP private key (armored, like the output of gpg --export-secret-key --armor) Nexus signs
#   with, as Sensitive (a plain string is refused, which keeps it out of the catalog stored by PuppetDB
#   too). Nexus returns it: Puppet compares it as a secret, never shown, so a new key is sent at the
#   next run. Nexus checks the key when it is saved: a malformed one is refused (400, Invalid GPG key
#   format), which fails the resource.
# @param terraform_signing_passphrase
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
# @param cleanup_policy_names
#   Apply a list of cleanup policies to the repository. Nexus refuses a policy that does not exist:
#   the nexus_cleanup_policy resources named here are applied first (see nexus_repository).
#
# @example A hosted repository for providers and modules built in house, signed with a PGP key
#   # The key in Hiera, encrypted (eyaml), with lookup_options convert_to: Sensitive
#   nexus::resource::repository::terraform::hosted { 'terraform-hosted':
#      terraform_signing_keypair => lookup('nexus_terraform_signing_keypair', Sensitive[String[1]]),
#   }
#
define nexus::resource::repository::terraform::hosted (
  Sensitive[String[1]] $terraform_signing_keypair,
  Optional[Sensitive[String[1]]] $terraform_signing_passphrase = undef,
  Enum['present', 'absent'] $ensure = 'present',
  Boolean $online = true,
  String[1] $storage_blob_store_name = $title,
  Boolean $storage_strict_content_type_validation = true,
  Enum['allow', 'allow_once', 'deny', 'ALLOW', 'ALLOW_ONCE', 'DENY'] $storage_write_policy = 'ALLOW_ONCE',
  Array[String[1]] $cleanup_policy_names = [],
) {
  # The signing key is sent as a secret: Nexus returns the private key, compared but never shown
  $signing = {
    'terraformSigning' => {
      'keypair'    => unwrap($terraform_signing_keypair),
      'passphrase' => unwrap($terraform_signing_passphrase),
    },
  }

  nexus_repository { $title:
    ensure     => $ensure,
    format     => 'terraform',
    type       => 'hosted',
    secrets    => Sensitive($signing),
    attributes => {
      'online'  => $online,
      'storage' => {
        'blobStoreName'               => $storage_blob_store_name,
        'strictContentTypeValidation' => $storage_strict_content_type_validation,
        'writePolicy'                 => upcase($storage_write_policy),
      },
      'cleanup' => {
        'policyNames' => $cleanup_policy_names,
      },
    },
  }
}
