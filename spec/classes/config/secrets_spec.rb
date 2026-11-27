# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::config::secrets' do
  let(:pre_condition) do
    <<~PUPPET
      class nexus { $work_dir = '/opt/sonatype-work/nexus3' $user = 'nexus' $group = 'nexus' }
      class nexus::package {}
      class nexus::service {}
      class nexus::config::device {}
      include nexus, nexus::package, nexus::service, nexus::config::device
    PUPPET
  end
  let(:params) { { key: sensitive('c2VjcmV0'), key_id: 'key-2026' } }
  let(:key_file) { catalogue.resource('File', '/opt/sonatype-work/nexus3/etc/secrets.json') }

  it 'writes the key file for the nexus user only, never shown, and restarts Nexus' do
    is_expected.to contain_file('/opt/sonatype-work/nexus3/etc/secrets.json')
      .with(owner: 'nexus', group: 'nexus', mode: '0600', show_diff: false)
      .that_notifies('Class[nexus::service]')
    expect(JSON.parse(key_file[:content])).to eq('active' => 'key-2026', 'keys' => [{ 'id' => 'key-2026', 'key' => 'c2VjcmV0' }])
    expect(key_file.sensitive_parameters).to include(:content)
  end

  it 'names the key file in nexus.properties' do
    is_expected.to contain_file_line('nexus-secrets-file')
      .with(path: '/opt/sonatype-work/nexus3/etc/nexus.properties', line: 'nexus.secrets.file=/opt/sonatype-work/nexus3/etc/secrets.json')
      .that_notifies('Class[nexus::service]')
  end

  it 'has the secrets encrypted again with the key once Nexus runs, with the digest of the key as Sensitive' do
    is_expected.to contain_nexus_secrets_key('key-2026').that_requires('Class[nexus::service]')
    key = catalogue.resource('Nexus_secrets_key', 'key-2026')
    expect(key[:key_digest]).to eq(Digest::SHA256.hexdigest('c2VjcmV0'))
    expect(key.sensitive_parameters).to include(:key_digest)
  end

  it 'keeps no backup of the key file' do
    is_expected.to contain_file('/opt/sonatype-work/nexus3/etc/secrets.json').with(backup: false)
  end

  context 'after a rotation' do
    let(:params) { { key: sensitive('bmV3'), key_id: 'key-2027', previous_keys: { 'key-2026' => sensitive('b2xk') } } }

    it 'keeps the previous keys in the file, the new one active' do
      expect(JSON.parse(key_file[:content])).to eq(
        'active' => 'key-2027', 'keys' => [{ 'id' => 'key-2027', 'key' => 'bmV3' }, { 'id' => 'key-2026', 'key' => 'b2xk' }],
      )
    end
  end

  context 'with the current key among the previous ones' do
    let(:params) { { key: sensitive('bmV3'), key_id: 'key-2027', previous_keys: { 'key-2027' => sensitive('b2xk') } } }

    it { is_expected.to compile.and_raise_error(%r{key-2027 is the current key}) }
  end

  context 'with the keys as plain strings and the previous ones as a Sensitive hash, as Hiera gives them' do
    let(:params) { { key: 'bmV3', key_id: 'key-2027', previous_keys: sensitive({ 'key-2026' => 'b2xk' }) } }

    it 'writes them all' do
      expect(JSON.parse(key_file[:content])['keys']).to eq([{ 'id' => 'key-2027', 'key' => 'bmV3' }, { 'id' => 'key-2026', 'key' => 'b2xk' }])
    end
  end

  context 'with a key JSON would have to escape' do
    let(:params) { { key: sensitive('a"b'), key_id: 'key-2027' } }

    it { is_expected.to compile.and_raise_error(%r{the key key-2027 must be written with letters, digits}) }
  end

  context 'without a key' do
    let(:params) { {} }

    it { is_expected.to compile.and_raise_error(%r{expects a value for parameter 'key'}) }
  end

  context 'before the class nexus' do
    let(:pre_condition) { 'class nexus::package {} class nexus::service {}' }

    it { is_expected.to compile.and_raise_error(%r{declare the class nexus first}) }
  end

  context 'without the rest api device' do
    let(:pre_condition) do
      <<~PUPPET
        class nexus { $work_dir = '/opt/sonatype-work/nexus3' $user = 'nexus' $group = 'nexus' }
        class nexus::package {}
        class nexus::service {}
        include nexus, nexus::package, nexus::service
      PUPPET
    end

    it { is_expected.to compile.and_raise_error(%r{the rest api device is needed}) }
  end
end
