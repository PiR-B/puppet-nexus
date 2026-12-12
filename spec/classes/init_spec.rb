require 'spec_helper'

describe 'nexus', type: :class do
  on_supported_os.each do |os, facts|
    context "on #{os}" do
      let(:facts) do
        facts
      end

      context 'no params set' do
        let(:params) { {} }

        it 'fails if no version configured' do
          expect { is_expected.to compile }.to raise_error(RSpec::Expectations::ExpectationNotMetError,
                                                           %r{nexus::version must be set when using package_type => src})
        end
      end

      context 'with invalid version set' do
        let(:params) do
          {
            'version' => '2.11.2',
          }
        end

        it 'fails if no version configured' do
          expect { is_expected.to compile }.to raise_error(RSpec::Expectations::ExpectationNotMetError,
                                                           %r{parameter 'version' expects an undef value or a match for Pattern})
        end
      end

      context 'with version and api resources' do
        include ProviderHelpers

        let(:facts) do
          facts[:puppet_settings_deviceconfig] = '/etc/puppetlabs/puppet/device.conf'
          facts[:puppet_settings_confdir]      = '/etc/puppetlabs'

          facts
        end

        let(:params) do
          {
            'version' => '3.37.3-02',
            'purge_default_repositories' => true,
          }
        end

        it { is_expected.to compile }
        it { is_expected.to contain_class('nexus') }
        it { is_expected.to contain_class('nexus::user') }
        it { is_expected.to contain_class('nexus::package') }
        it { is_expected.to contain_class('nexus::config') }
        it { is_expected.to contain_class('nexus::config::properties') }
        it { is_expected.to contain_class('nexus::config::vmoptions').that_notifies('Class[nexus::service]') }
        it { is_expected.to contain_class('nexus::service') }
        it { is_expected.to contain_class('nexus::config::admin') }
        it { is_expected.to contain_class('nexus::config::eula').that_requires('Class[nexus::config::admin]') }
        it { is_expected.to contain_class('nexus::config::telemetry').that_requires('Class[nexus::config::eula]') }
        it { is_expected.to contain_class('nexus::config::base_url').that_requires('Class[nexus::config::telemetry]') }
        it { is_expected.to contain_class('nexus::config::anonymous') }
        it { is_expected.to contain_class('nexus::config::default_repositories') }
        it { is_expected.to contain_class('nexus::config::device') }
        it { is_expected.to contain_class('nexus::config::email') }

        context 'with a user whose role names a privilege on a repository' do
          include ProviderHelpers

          let(:pre_condition) do
            <<~PUPPET
              nexus::resource::repository::raw::hosted { 'files': }
              nexus_privilege { 'files-read': type => 'repository-view', format => 'raw', repository => 'files', actions => ['read'] }
              nexus_role { 'reader': privileges => ['files-read'] }
              nexus_user { 'ci': password => 'x', first_name => 'CI', last_name => 'P', email_address => 'ci@example.com', roles => ['reader'] }
            PUPPET
          end

          it { is_expected.to compile }
          it { is_expected.to contain_nexus_user('ci').that_requires('Class[nexus::config::admin]') }
          it { is_expected.to contain_nexus_role('reader').that_requires('Class[nexus::config::admin]') }
          it { is_expected.to contain_class('nexus::config::admin').that_requires('Class[nexus::service]') }
        end

        context 'with the protection against server side request forgery, included after the class as the README does' do
          include ProviderHelpers

          let(:post_condition) do
            <<~PUPPET
              class { 'nexus::config::ssrf_protection': allowed_domains => ['smtp.example.com'] }
              include nexus::config::http
              nexus_ldap_server { 'directory': host => 'ldap.example.com', port => 389, search_base => 'dc=example,dc=com' }
              nexus_capability { 'baseurl': properties => { 'url' => 'https://nexus.example.com' } }
              nexus::resource::repository::raw::hosted { 'files': }
              nexus_repository_webhook { 'files': repository => 'files', events => ['component'], url => 'https://hooks.example.com' }
            PUPPET
          end

          it { is_expected.to compile.with_all_deps }
          it { is_expected.to contain_nexus_setting('security/ssrf-protection').that_comes_before('Nexus_setting[email]') }
          it { is_expected.to contain_nexus_setting('security/ssrf-protection').that_comes_before('Nexus_setting[http]') }
          it { is_expected.to contain_nexus_setting('security/ssrf-protection').that_comes_before('Nexus_ldap_server[directory]') }
          it { is_expected.to contain_nexus_setting('security/ssrf-protection').that_comes_before('Nexus_capability[baseurl]') }
          it { is_expected.to contain_nexus_setting('security/ssrf-protection').that_comes_before('Nexus_repository_webhook[files]') }
          it { is_expected.to contain_nexus_setting('security/ssrf-protection').that_comes_before('Nexus_repository[files]') }
          it { is_expected.to contain_nexus_setting('security/ssrf-protection').that_requires('Class[nexus::config::admin]') }
        end

        context 'with a repository, a role naming its privileges and the anonymous user given that role' do
          include ProviderHelpers

          let(:pre_condition) do
            <<~PUPPET
              nexus::resource::repository::docker::hosted { 'docker-team': docker_http_port => 8082 }
              nexus_role { 'docker-team-read': privileges => ['nx-repository-view-docker-docker-team-read'], roles => [] }
              nexus_role { 'docker-team-write': privileges => ['nx-repository-view-docker-docker-team-edit'], roles => [] }
              nexus_user { 'team-ci': password => 'x', first_name => 'Team', last_name => 'CI', email_address => 'ci@example.com', roles => ['docker-team-write'] }
              class { 'nexus::config::anonymous': enabled => true, roles => ['docker-team-read'] }
            PUPPET
          end

          it 'compiles without a dependency cycle' do
            is_expected.to compile
          end

          # rspec-puppet's relationship matchers evaluate an autorequire without the catalog: ask the catalog itself
          it 'applies the roles after the repository whose privileges they name' do
            ral = catalogue.to_ral
            ['docker-team-write', 'docker-team-read'].each do |role|
              expect(ral.resource("Nexus_role[#{role}]").autorequire(ral).map { |edge| edge.source.ref }).to include('Nexus_repository[docker-team]')
            end
          end

          it { is_expected.to contain_nexus_user('team-ci').that_requires('Nexus_role[docker-team-write]') }
          it { is_expected.to contain_nexus_user('anonymous').that_requires('Nexus_role[docker-team-read]') }
          it { is_expected.to contain_nexus_user('anonymous').that_requires('Class[nexus::config::admin]') }
          it { is_expected.to contain_class('nexus::config::anonymous').that_requires('Class[nexus::config::base_url]') }
          it { is_expected.to contain_class('nexus::config::realms').that_requires('Class[nexus::config::anonymous]') }
        end

        context 'with the roles of the anonymous user and rest api resources applied after Class[nexus]' do
          include ProviderHelpers

          let(:pre_condition) do
            <<~PUPPET
              class { 'nexus::config::anonymous': enabled => true, roles => ['docker-team-read'] }
              nexus::resource::blobstore::file { 'docker-team': require => Class['nexus'] }
              nexus::resource::repository::docker::hosted { 'docker-team': require => Class['nexus'] }
              nexus_role { 'docker-team-read': privileges => ['nx-repository-view-docker-docker-team-read'], roles => [], require => Class['nexus'] }
              nexus_setting { 'security/user-token': attributes => { 'enabled' => true }, require => Class['nexus'] }
            PUPPET
          end

          # the user waits for its role, which waits for Class[nexus]: the user is not contained in it;
          # the default repositories removed in Class[nexus] do not wait for the blobstore nor the setting
          it 'compiles without a dependency cycle' do
            is_expected.to compile
          end

          it { is_expected.to contain_nexus_user('anonymous').that_requires('Nexus_role[docker-team-read]') }
          it { is_expected.to contain_nexus_user('anonymous').that_requires('Class[nexus::config::admin]') }
          it { is_expected.to contain_nexus_repository('maven-central').with_ensure('absent').that_requires('Class[nexus::config::admin]') }
          it { is_expected.to contain_nexus_repository('docker-team').that_requires(['Nexus_blobstore[docker-team]', 'Nexus_setting[security/user-token]']) }
        end

        context 'with the default repositories removed and a blobstore removed' do
          include ProviderHelpers

          let(:pre_condition) do
            <<~PUPPET
              nexus_blobstore { 'old': ensure => 'absent' }
              nexus_blobstore { 'new': type => 'file', attributes => { 'path' => 'new' } }
              nexus_setting { 'security/user-token': attributes => { 'enabled' => true } }
              nexus_repository { 'gone': ensure => 'absent' }
              nexus_repository { 'kept': format => 'raw', type => 'hosted', attributes => { 'storage' => { 'blobStoreName' => 'new' } } }
            PUPPET
          end

          it { is_expected.to compile }
          it { is_expected.to contain_nexus_repository('maven-central').that_comes_before('Nexus_blobstore[old]') }
          it { is_expected.to contain_nexus_repository('gone').that_comes_before('Nexus_blobstore[old]') }
          it { is_expected.to contain_nexus_repository('kept').that_comes_before('Nexus_blobstore[old]') }
          it { is_expected.to contain_nexus_repository('kept').that_requires(['Nexus_blobstore[new]', 'Nexus_setting[security/user-token]']) }
          it { is_expected.not_to contain_nexus_repository('gone').that_requires('Nexus_blobstore[new]') }
          it { is_expected.not_to contain_nexus_repository('maven-central').that_requires('Nexus_setting[security/user-token]') }
        end

        context 'with the roles of the anonymous user and a role naming no repository applied after Class[nexus]' do
          include ProviderHelpers

          let(:pre_condition) do
            <<~PUPPET
              class { 'nexus::config::anonymous': enabled => true, roles => ['public-read'] }
              nexus_role { 'public-read': privileges => ['nx-healthcheck-read'], roles => [], require => Class['nexus'] }
            PUPPET
          end

          it 'compiles without a dependency cycle' do
            is_expected.to compile
          end
        end

        context 'with a blobstore declared without ensure and a secrets key' do
          include ProviderHelpers

          let(:pre_condition) { "nexus_blobstore { 'files': type => 'file', attributes => { 'path' => 'files' } }" }
          let(:post_condition) { "class { 'nexus::config::secrets': key => 'c2VjcmV0', key_id => 'key-2026' }" }

          it { is_expected.to compile }
          it { is_expected.to contain_nexus_blobstore('files').that_requires('Class[nexus::config::admin]') }
          it { is_expected.to contain_nexus_secrets_key('key-2026').that_comes_before('Class[nexus::config::admin]') }
          it { is_expected.to contain_nexus_secrets_key('key-2026').that_requires('Class[nexus::config::device]') }

          it 'writes device.conf before the secrets key, whose read waits for Nexus through the device' do
            is_expected.to contain_concat('/etc/puppetlabs/puppet/device.conf').that_comes_before('Nexus_secrets_key[key-2026]')
          end
        end

        context 'with the admin password' do
          include ProviderHelpers

          let(:params) { { 'version' => '3.37.3-02', 'purge_default_repositories' => true } }
          let(:pre_condition) { "class { 'nexus::config::admin': password => Sensitive('admin-secret') }" }
          let(:credentials) { catalogue.resource('File', '/etc/puppetlabs/puppet/devices/localhost_nexus_rest_api.conf') }

          it 'writes the credentials file of the device itself, Sensitive, never shown and with no backup' do
            expect(credentials[:mode]).to eq('0600')
            expect(credentials[:show_diff]).to be(false)
            expect(credentials[:backup]).to be(false)
            expect(credentials.sensitive_parameters).to include(:content)
            expect(JSON.parse(credentials[:content])).to include('username' => 'admin', 'password' => 'admin-secret')
          end

          it 'writes device.conf before the admin user, the first rest api read' do
            is_expected.to contain_concat('/etc/puppetlabs/puppet/device.conf').that_comes_before('Class[nexus::config::admin]')
          end

          context 'with the previous password, for the run that changes it' do
            let(:pre_condition) { "class { 'nexus::config::admin': password => Sensitive('new-secret'), previous_password => Sensitive('admin-secret') }" }

            it 'writes both' do
              expect(JSON.parse(credentials[:content])).to include('password' => 'new-secret', 'previous_password' => 'admin-secret')
            end
          end

          it 'gives device_manager its url only, so that no parameter holds the password in clear' do
            is_expected.to contain_device_manager('localhost_nexus_rest_api').with(
              type: 'nexus_rest_api', url: 'file:///etc/puppetlabs/puppet/devices/localhost_nexus_rest_api.conf', credentials: {},
            )
          end
        end
      end

      context 'with a version set' do
        let(:params) do
          {
            'version' => '3.37.3-02',
            'manage_api_resources' => false,
          }
        end

        it { is_expected.to contain_class('nexus') }
        it { is_expected.to contain_class('nexus::user') }

        it {
          is_expected.to contain_group('nexus').with(
            'ensure' => 'present',
          )
        }

        it {
          is_expected.to contain_user('nexus').with(
            'ensure'  => 'present',
            'comment' => 'Nexus User',
            'gid'     => 'nexus',
            'home'    => '/opt/sonatype',
            'shell'   => '/bin/sh',
            'system'  => true,
            'require' => 'Group[nexus]',
          )
        }

        it {
          is_expected.to contain_file('/opt/sonatype/.java').with(
            'ensure'  => 'directory',
            'owner'   => 'nexus',
            'group'   => 'nexus',
            'mode'    => '0700',
          )
          is_expected.to contain_file('/opt/sonatype/.java/.userPrefs').with(
            'ensure'  => 'directory',
            'owner'   => 'nexus',
            'group'   => 'nexus',
            'mode'    => '0700',
          )
        }

        it {
          is_expected.to contain_class('nexus::package').that_requires(
            'Class[nexus::user]',
          )
        }

        it 'manages the nexus config' do
          is_expected.to contain_class('nexus::config::properties').that_requires(
            'Class[nexus::package]',
          ).that_notifies('Class[nexus::service]')

          is_expected.to contain_file_line('nexus-application-host').with(
            'path'  => '/opt/sonatype/sonatype-work/nexus3/etc/nexus.properties',
            'match' => '^application-host=',
            'line'  => 'application-host=127.0.0.1',
          )

          is_expected.to contain_file_line('nexus-application-port').with(
            'path'  => '/opt/sonatype/sonatype-work/nexus3/etc/nexus.properties',
            'match' => '^application-port=',
            'line'  => 'application-port=8081',
          )
        end

        it {
          is_expected.to contain_class('nexus::service').that_subscribes_to(
            'Class[nexus::config::properties]',
          )
        }

        it {
          is_expected.to contain_archive('/opt/sonatype/nexus-3.37.3-02-unix.tar.gz').with(
            'creates'      => '/opt/sonatype/nexus-3.37.3-02',
            'extract'      => true,
            'extract_path' => '/opt/sonatype/.staging-3.37.3-02',
            'source'       => 'https://download.sonatype.com/nexus/3/nexus-3.37.3-02-unix.tar.gz',
          )
          is_expected.to contain_file('/opt/sonatype').with(
            'ensure'  => 'directory',
            'backup'  => false,
            'force'   => true,
            'purge'   => true,
            'recurse' => true,
            'ignore'  => [
              'nexus-3.37.3-02',
              'sonatype-work',
            ],
          )
        }

        it 'extracts into a staging directory, then moves the version into place' do
          is_expected.to contain_exec('nexus-3.37.3-02 staging').with(
            'command'  => "rm -rf '/opt/sonatype/.staging-3.37.3-02' && mkdir -p '/opt/sonatype/.staging-3.37.3-02'",
            'provider' => 'shell',
            'creates'  => '/opt/sonatype/nexus-3.37.3-02',
          ).that_comes_before('Archive[/opt/sonatype/nexus-3.37.3-02-unix.tar.gz]')
          is_expected.to contain_exec('nexus-3.37.3-02 install').with(
            'command'  => [
              "if [ -d '/opt/sonatype/.staging-3.37.3-02/sonatype-work' ]; then cp -a '/opt/sonatype/.staging-3.37.3-02/sonatype-work' '/opt/sonatype/'; fi",
              "mv '/opt/sonatype/.staging-3.37.3-02/nexus-3.37.3-02' '/opt/sonatype/nexus-3.37.3-02'",
              "{ rm -rf '/opt/sonatype/.staging-3.37.3-02' || true; }",
            ].join(' && '),
            'provider' => 'shell',
            'creates'  => '/opt/sonatype/nexus-3.37.3-02',
          ).that_requires('Archive[/opt/sonatype/nexus-3.37.3-02-unix.tar.gz]')
        end

        it 'purges the previous versions once the new one is in place, before the service' do
          is_expected.to contain_file('/opt/sonatype')
            .that_requires('Exec[nexus-3.37.3-02 install]')
            .that_comes_before('Class[nexus::service]')
        end

        it 'restarts the service when a new version is installed' do
          is_expected.to contain_exec('nexus-3.37.3-02 install').that_notifies('Class[nexus::service]')
        end

        it 'manages the service' do
          is_expected.to contain_file('/lib/systemd/system/nexus.service').with_content(%r{^SuccessExitStatus=143$})
          is_expected.to contain_service('nexus').with(
            'ensure' => 'running',
            'enable' => true,
          )
        end

        it 'manages the working directory' do
          permission = {
            'ensure'  => 'directory',
            'owner'   => 'nexus',
            'group'   => 'nexus',
            'require' => 'Exec[nexus-3.37.3-02 install]',
          }

          is_expected.to contain_file('/opt/sonatype/sonatype-work/nexus3').with(permission)
          is_expected.to contain_file('/opt/sonatype/sonatype-work/nexus3/etc').with(permission)
          is_expected.to contain_file('/opt/sonatype/sonatype-work/nexus3/log').with(permission)
          is_expected.to contain_file('/opt/sonatype/sonatype-work/nexus3/orient').with(permission)
          is_expected.to contain_file('/opt/sonatype/sonatype-work/nexus3/tmp').with(permission)
        end

        it 'does not have a user or group if nexus_manage_user is false' do
          params['manage_user'] = false

          is_expected.not_to contain_group('nexus')
          is_expected.not_to contain_user('nexus')
        end
      end

      context 'using pkg package type' do
        let(:params) do
          {
            'package_type' => 'pkg',
          }
        end

        it { is_expected.to compile }
        it {
          is_expected.to contain_package('nexus').with(
            'ensure' => 'installed',
          )
        }
      end
    end
  end
end

# vim: sw=2 ts=2 sts=2 et :
