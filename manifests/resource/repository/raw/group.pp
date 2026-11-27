# @summary Resource to manage raw group repository
#
# A raw group serves the files of its member repositories under one url, like a hosted repository
# for files uploaded by hand and a proxy for files fetched from a remote.
#
# @param repositories
#   The member repositories, in the order Nexus looks for a file in them. Nexus refuses a member
#   that does not exist: the members in the catalog are applied first.
# @param ensure
#   Define if the resource should be created/present or deleted/absent.
# @param online
#   Enable this repository in nexus repository manager that it can be used.
# @param storage_blob_store_name
#   The name of the blobstore inside of nexus repository manager to be used. We suggest to use a own blobstore for each
#   defined repository.
# @param storage_strict_content_type_validation
#   Validate that all content uploaded to this repository is of a MIME type appropriate for the repository format.
# @param content_disposition
#   Whether a browser shows a file (INLINE) or downloads it (ATTACHMENT).
#
# @example Files uploaded by hand and release files fetched from GitHub under one url
#   nexus::resource::repository::raw::group { 'files':
#     repositories => ['raw-hosted', 'github-releases'],
#   }
#
define nexus::resource::repository::raw::group (
  Array[String[1], 1] $repositories,
  Enum['present', 'absent'] $ensure = 'present',
  Boolean $online = true,
  String[1] $storage_blob_store_name = $title,
  Boolean $storage_strict_content_type_validation = true,
  Enum['INLINE', 'ATTACHMENT'] $content_disposition = 'ATTACHMENT',
) {
  nexus_repository { $title:
    ensure     => $ensure,
    format     => 'raw',
    type       => 'group',
    attributes => {
      'online'  => $online,
      'storage' => {
        'blobStoreName'               => $storage_blob_store_name,
        'strictContentTypeValidation' => $storage_strict_content_type_validation,
      },
      'group'   => {
        'memberNames' => $repositories,
      },
      'raw'     => {
        'contentDisposition' => $content_disposition,
      },
    },
  }
}
