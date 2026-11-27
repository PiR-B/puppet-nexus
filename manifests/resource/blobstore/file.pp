# @summary Resource to manage (local) file blobstore
#
# @param ensure
#   Define if the resource should be created/present or deleted/absent
# @param path
#   The (local) path of the disk where the content of the blobstore should be stored. Non absolute paths will use the
#   working directory as base path. The nexus (service) user needs write access to this path.
# @param soft_quota
#   A soft quota, which Nexus does not enforce: once it is exceeded, the "Blob Stores Quota" status
#   check (/service/rest/v1/status/check) turns unhealthy and a warning is logged. type is
#   spaceUsedQuota (the blobstore uses more than limit) or spaceRemainingQuota (less than limit is
#   left on its disk); limit is in bytes (the rest api documentation says megabytes, but Nexus reads
#   bytes). Unset, the blobstore has no quota, and one set in Nexus is removed.
#
# @example
#   nexus::resource::blobstore::file { 'apt-hosted': }
#
# @example Report when less than 10 GB is left on the disk of the blobstore
#   nexus::resource::blobstore::file { 'docker-hosted':
#     soft_quota => { 'type' => 'spaceRemainingQuota', 'limit' => 10737418240 },
#   }
#
define nexus::resource::blobstore::file (
  Enum['present', 'absent'] $ensure = 'present',
  Variant[Stdlib::Absolutepath, String[1]] $path = $title,
  Optional[Struct[{
        type  => Enum['spaceUsedQuota', 'spaceRemainingQuota'],
        limit => Integer[1],
  }]] $soft_quota = undef,
) {
  nexus_blobstore { $title:
    ensure     => $ensure,
    type       => 'file',
    attributes => {
      softQuota => $soft_quota,
      path      => $path,
    },
    require    => [
      Class['nexus::service'],
    ],
  }
}
