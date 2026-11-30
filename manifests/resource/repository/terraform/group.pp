# @summary Resource to manage terraform group repository
#
# A terraform group serves the providers and modules of its member repositories under one url, like
# a hosted repository for those built in house and a proxy of the public Terraform registry.
#
# @param repositories
#   The member repositories, in the order Nexus looks for a provider or a module in them. Nexus
#   refuses a member that does not exist: the members in the catalog are applied first.
# @param terraform_require_authentication
#   Require a login to read the group, even where anonymous access is on.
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
# @example Providers built in house and the public Terraform registry under one url
#   nexus::resource::repository::terraform::group { 'terraform':
#     repositories => ['terraform-hosted', 'terraform-registry'],
#   }
#
define nexus::resource::repository::terraform::group (
  Array[String[1], 1] $repositories,
  Boolean $terraform_require_authentication = false,
  Enum['present', 'absent'] $ensure = 'present',
  Boolean $online = true,
  String[1] $storage_blob_store_name = $title,
  Boolean $storage_strict_content_type_validation = true,
) {
  nexus_repository { $title:
    ensure     => $ensure,
    format     => 'terraform',
    type       => 'group',
    attributes => {
      'online'    => $online,
      'storage'   => {
        'blobStoreName'               => $storage_blob_store_name,
        'strictContentTypeValidation' => $storage_strict_content_type_validation,
      },
      'group'     => {
        'memberNames' => $repositories,
      },
      'terraform' => {
        'requireAuthentication' => $terraform_require_authentication,
      },
    },
  }
}
