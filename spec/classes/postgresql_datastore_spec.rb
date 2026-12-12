# frozen_string_literal: true

require 'spec_helper'

describe 'nexus', type: :class do
  let(:facts) do
    on_supported_os.values.first.merge(puppet_settings_deviceconfig: '/etc/puppetlabs/puppet/device.conf', puppet_settings_confdir: '/etc/puppetlabs')
  end
  let(:store_file) { '/opt/sonatype/sonatype-work/nexus3/etc/fabric/nexus-store.properties' }
  let(:datastore) do
    { 'version' => '3.98.3-01', 'manage_datastore' => true, 'postgresql_username' => 'nexus',
      'postgresql_jdbcurl' => 'jdbc:postgresql://db.example.com:5432/nexus' }
  end

  context 'with a PostgreSQL data store and its password as Sensitive' do
    let(:params) { datastore.merge('postgresql_password' => sensitive('Secr3t-pw')) }

    it { is_expected.to compile.with_all_deps }

    it 'sets the connection in the file Nexus reads, in its data directory, compared by value' do
      is_expected.to contain_nexus_store_properties(store_file).with(
        properties: { 'name' => 'nexus', 'type' => 'jdbc', 'jdbcUrl' => 'jdbc:postgresql://db.example.com:5432/nexus', 'username' => 'nexus' },
      ).that_requires("File[#{store_file}]")
    end

    it 'keeps the password Sensitive, out of the catalog PuppetDB stores' do
      expect(catalogue.resource('Nexus_store_properties', store_file).sensitive_parameters).to include(:password)
    end

    it 'makes the file readable by the user of Nexus only' do
      is_expected.to contain_file(store_file).with(ensure: 'file', owner: 'nexus', group: 'nexus', mode: '0600')
      is_expected.to contain_file('/opt/sonatype/sonatype-work/nexus3/etc/fabric').with(ensure: 'directory', owner: 'nexus', mode: '0700')
    end

    it 'writes no line holding the password and no file in the version directory, and removes the one earlier versions wrote there' do
      is_expected.not_to contain_file_line('nexus-postgresql-password')
      is_expected.to contain_file('/opt/sonatype/nexus-3.98.3-01/etc/fabric/nexus-store.properties').with(ensure: 'absent')
    end

    it 'restarts Nexus when the connection changes, not when the mode Nexus gives the file at start is set back' do
      is_expected.to contain_class('nexus::config::postgresql_datastore').that_requires('Class[nexus::package]')
      is_expected.to contain_nexus_store_properties(store_file).that_notifies('Class[nexus::service]')
      expect(catalogue.resource('File', store_file)[:notify]).to be_nil
      expect(catalogue.resource('Class', 'Nexus::Config::Postgresql_datastore')[:notify]).to be_nil
    end
  end

  context 'with the size of the connection pool' do
    let(:params) { datastore.merge('postgresql_password' => sensitive('Secr3t-pw'), 'postgresql_maximum_pool_size' => 40) }

    it { is_expected.to compile.with_all_deps }

    it 'sets maximumPoolSize with the connection' do
      is_expected.to contain_nexus_store_properties(store_file).with(
        properties: { 'name' => 'nexus', 'type' => 'jdbc', 'jdbcUrl' => 'jdbc:postgresql://db.example.com:5432/nexus', 'username' => 'nexus',
                      'maximumPoolSize' => '40' },
      ).that_notifies('Class[nexus::service]')
    end
  end

  context 'with a pool size of 0' do
    let(:params) { datastore.merge('postgresql_password' => sensitive('Secr3t-pw'), 'postgresql_maximum_pool_size' => 0) }

    it { is_expected.to compile.and_raise_error(%r{postgresql_maximum_pool_size}) }
  end

  context 'with a PostgreSQL data store and its password as a String' do
    let(:params) { datastore.merge('postgresql_password' => 'Secr3t-pw') }

    it { is_expected.to compile.with_all_deps }
    it { is_expected.to contain_nexus_store_properties(store_file) }
  end

  context 'without the PostgreSQL parameters' do
    let(:params) { { 'version' => '3.98.3-01', 'manage_datastore' => true } }

    it { is_expected.to compile.with_all_deps }
    it { is_expected.not_to contain_class('nexus::config::postgresql_datastore') }
    it { is_expected.not_to contain_nexus_store_properties(store_file) }
  end
end
