# @summary
#   Install the Nexus Repository Manager package
#
# @api private
#
class nexus::package {
  assert_private()

  case $nexus::package_type {
    'src': {
      if !$nexus::version {
        fail('nexus::version must be set when using package_type => src')
      }

      if $nexus::java_runtime {
        $nexus_archive = "nexus-${nexus::version}-${nexus::java_runtime}-unix.tar.gz"
      } elsif versioncmp($nexus::version, '3.80.0') >= 0 {
        $arch = regsubst($facts['os']['hardware'], '^aarch64$', 'aarch_64')
        $nexus_archive = "nexus-${nexus::version}-linux-${arch}.tar.gz"
      } elsif versioncmp($nexus::version, '3.78.0') >= 0 {
        $hardware      = regsubst($facts['os']['hardware'], '_','-')
        $nexus_archive = "nexus-unix-${hardware}-${nexus::version}.tar.gz"
      } else {
        $nexus_archive = "nexus-${nexus::version}-unix.tar.gz"
      }

      $download_url = "${nexus::download_site}/${nexus_archive}"
      $dl_file      = "${nexus::download_folder}/${nexus_archive}"
      $install_dir  = "${nexus::install_root}/nexus-${nexus::version}"
      $staging_dir  = "${nexus::install_root}/.staging-${nexus::version}"

      extlib::mkdir_p($nexus::install_root)

      # The archive is extracted into a staging directory on the same filesystem, then the new
      # version is moved into place. An extraction that fails halfway (like on a full disk) leaves
      # no install_dir behind: the next run extracts again instead of starting Nexus on a broken
      # install. Each resource checks install_dir: a version already installed changes nothing.
      exec { "nexus-${nexus::version} staging":
        command  => "rm -rf '${staging_dir}' && mkdir -p '${staging_dir}'",
        path     => ['/usr/bin', '/bin', '/usr/sbin', '/sbin'],
        provider => 'shell',
        creates  => $install_dir,
      }
      -> archive { $dl_file:
        source        => $download_url,
        extract       => true,
        extract_path  => $staging_dir,
        checksum_url  => "${download_url}.sha1",
        checksum_type => 'sha1',
        proxy_server  => $nexus::download_proxy,
        creates       => $install_dir,
        user          => 'root',
        group         => 'root',
      }
      # The work directory of the archive is copied over the install root, as the extraction into
      # it did before, then the version directory is renamed into place.
      -> exec { "nexus-${nexus::version} install":
        command  => [
          "if [ -d '${staging_dir}/sonatype-work' ]; then cp -a '${staging_dir}/sonatype-work' '${nexus::install_root}/'; fi",
          "mv '${staging_dir}/nexus-${nexus::version}' '${install_dir}'",
          "{ rm -rf '${staging_dir}' || true; }",
        ].join(' && '),
        path     => ['/usr/bin', '/bin', '/usr/sbin', '/sbin'],
        provider => 'shell',
        creates  => $install_dir,
      }

      # Prevent "Couldn't flush user prefs" error - https://issues.sonatype.org/browse/NEXUS-3671
      file { ["${nexus::install_root}/.java", "${nexus::install_root}/.java/.userPrefs"]:
        ensure => directory,
        owner  => $nexus::user,
        group  => $nexus::group,
        mode   => '0700',
      }

      if $nexus::purge_installations {
        File <| title == $nexus::install_root |> {
          ensure  => 'directory',
          backup  => false,
          force   => true,
          purge   => true,
          recurse => true,
          ignore  => [
            "nexus-${nexus::version}",
            'sonatype-work',
          ],
          require => [
            Archive[$dl_file],
            Exec["nexus-${nexus::version} install"],
          ],
          before  => [
            Class['nexus::service'],
          ],
        }
      }

      if $nexus::manage_work_dir {
        $directories = [
          $nexus::work_dir,
          "${nexus::work_dir}/etc",
          "${nexus::work_dir}/log",
          "${nexus::work_dir}/orient",
          "${nexus::work_dir}/tmp",
        ]

        file { $directories:
          ensure  => directory,
          owner   => $nexus::user,
          group   => $nexus::group,
          require => Exec["nexus-${nexus::version} install"],
        }
      }
    }
    'pkg': {
      $install_dir = "${nexus::install_root}/nexus"
      package { $nexus::package_name:
        ensure => $nexus::package_ensure,
      }
    }
    default: {
      fail("Unknown value for nexus::package_type: ${nexus::package_type}")
    }
  }
}
