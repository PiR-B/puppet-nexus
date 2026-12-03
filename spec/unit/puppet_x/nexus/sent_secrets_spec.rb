# frozen_string_literal: true

require 'spec_helper'
require 'digest'
require 'tmpdir'
require_relative '../../../../lib/puppet_x/nexus/sent_secrets'

describe PuppetX::Nexus::SentSecrets do
  let(:vardir) { Dir.mktmpdir }
  let(:record) { File.join(vardir, 'nexus', 'sent_secrets.json') }
  let(:sensitive) { ->(value) { Puppet::Pops::Types::PSensitiveType::Sensitive.new(value) } }

  before(:each) { Puppet[:vardir] = vardir }
  after(:each) { FileUtils.rm_rf(vardir) }

  it 'leaves secrets the manifest does not give unmanaged' do
    expect(described_class.insync?('nexus_ldap_server', 'directory', nil)).to be(true)
    expect(File).not_to exist(record)
  end

  it 'sends once the secrets of a resource it has no record of' do
    expect(described_class.insync?('nexus_ldap_server', 'directory', 'bind-password')).to eq([false, described_class::UNRECORDED])
  end

  it 'is in sync with the secrets last sent, and reports another value without showing it' do
    described_class.sent('nexus_ldap_server', 'directory', sensitive.call('bind-password'))
    expect(described_class.insync?('nexus_ldap_server', 'directory', sensitive.call('bind-password'))).to be(true)
    expect(described_class.insync?('nexus_ldap_server', 'directory', 'bind-password')).to be(true)
    expect(described_class.insync?('nexus_ldap_server', 'directory', sensitive.call('rotated'))).to eq([false, 'changed (it differs from the one last sent)'])
  end

  it 'keeps one record per type and name' do
    described_class.sent('nexus_repository', 'docker-hub', { 'httpClient' => { 'authentication' => { 'password' => 'a' } } })
    described_class.sent('nexus_setting', 'docker-hub', { 'password' => 'b' })
    expect(described_class.insync?('nexus_repository', 'docker-hub', { 'httpClient' => { 'authentication' => { 'password' => 'a' } } })).to be(true)
    expect(described_class.insync?('nexus_setting', 'docker-hub', { 'password' => 'b' })).to be(true)
    expect(described_class.insync?('nexus_repository', 'other', { 'httpClient' => { 'authentication' => { 'password' => 'a' } } })).to eq([false, described_class::UNRECORDED])
  end

  it 'compares nested secrets whatever the order of their keys, the kind of their keys or where Sensitive wraps them' do
    described_class.sent('nexus_repository', 'apk', sensitive.call({ 'alpineSigning' => { 'keypair' => 'k', 'passphrase' => 'p' }, 'httpClient' => { 'authentication' => { 'password' => 'x' } } }))
    expect(described_class.insync?('nexus_repository', 'apk', { httpClient: { authentication: { password: sensitive.call('x') } }, alpineSigning: { passphrase: 'p', keypair: 'k' } })).to be(true)
    expect(described_class.insync?('nexus_repository', 'apk', { 'alpineSigning' => { 'keypair' => 'k', 'passphrase' => 'new' }, 'httpClient' => { 'authentication' => { 'password' => 'x' } } }))
      .to eq([false, described_class::CHANGED])
  end

  it 'records a keyed digest, never the secrets, in a file readable by its owner only' do
    described_class.sent('nexus_ldap_server', 'directory', 'bind-password')
    content = File.read(record)
    expect(content).not_to include('bind-password')
    expect(content).not_to include(Digest::SHA256.hexdigest('bind-password'))
    expect(Puppet::Util::Json.load(content)['sent'].keys).to eq(['nexus_ldap_server/directory'])
    expect(File.stat(record).mode & 0o777).to eq(0o600)
  end

  it 'forgets the record of a removed resource, and secrets no longer given' do
    described_class.sent('nexus_ldap_server', 'directory', 'bind-password')
    described_class.sent('nexus_ldap_server', 'other', 'bind-password')
    described_class.forget('nexus_ldap_server', 'directory')
    described_class.sent('nexus_ldap_server', 'other', nil)
    expect(described_class.insync?('nexus_ldap_server', 'directory', 'bind-password')).to eq([false, described_class::UNRECORDED])
    expect(described_class.insync?('nexus_ldap_server', 'other', 'bind-password')).to eq([false, described_class::UNRECORDED])
  end

  it 'sends every secret again rather than failing when the record is damaged' do
    FileUtils.mkdir_p(File.dirname(record))
    File.write(record, 'not json')
    expect(described_class.insync?('nexus_ldap_server', 'directory', 'bind-password')).to eq([false, described_class::UNRECORDED])
    described_class.sent('nexus_ldap_server', 'directory', 'bind-password')
    expect(described_class.insync?('nexus_ldap_server', 'directory', 'bind-password')).to be(true)
  end
end
