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
# @param compact_cron
#   A Quartz cron expression (seconds first, in the time zone of the Nexus server), like
#   '0 0 2 * * ?' for every day at 02:00: a nexus_task named "Compact blob store <title>" compacts
#   the blobstore on that schedule. The cleanup policies and the deletions only mark the content as
#   deleted: the disk space is freed when the blobstore is compacted. Unset, no task is managed (a
#   task of that name made by hand is left as it is). With ensure absent, the task is removed
#   before the blobstore.
#
# @example A file blobstore in the work directory
#   nexus::resource::blobstore::file { 'apt-hosted': }
#
# @example Report when less than 10 GB is left on the disk of the blobstore
#   nexus::resource::blobstore::file { 'docker-hosted':
#     soft_quota => { 'type' => 'spaceRemainingQuota', 'limit' => 10737418240 },
#   }
#
# @example Compact the blobstore every Sunday at 03:00
#   nexus::resource::blobstore::file { 'docker-proxy':
#     compact_cron => '0 0 3 ? * SUN',
#   }
#
define nexus::resource::blobstore::file (
  Enum['present', 'absent'] $ensure = 'present',
  Variant[Stdlib::Absolutepath, String[1]] $path = $title,
  Optional[Struct[{
        type  => Enum['spaceUsedQuota', 'spaceRemainingQuota'],
        limit => Integer[1],
  }]] $soft_quota = undef,
  Optional[String[1]] $compact_cron = undef,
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

  if $compact_cron {
    $compact_task = "Compact blob store ${title}"

    if $ensure == 'present' {
      nexus_task { $compact_task:
        ensure          => 'present',
        type            => 'blobstore.compact',
        frequency       => 'cron',
        cron_expression => $compact_cron,
        properties      => { 'blobstoreName' => $title },
        require         => Nexus_blobstore[$title],
      }
    } else {
      nexus_task { $compact_task:
        ensure => 'absent',
        before => Nexus_blobstore[$title],
      }
    }
  }
}
