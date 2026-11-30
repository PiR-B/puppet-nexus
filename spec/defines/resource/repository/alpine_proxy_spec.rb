# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::resource::repository::alpine::proxy' do
  let(:title) { 'alpine-proxy' }
  let(:params) do
    { proxy_remote_url: 'https://dl-cdn.alpinelinux.org/alpine/', alpine_signing_keypair: sensitive('rsa-key'), cleanup_policy_names: ['unused'] }
  end
  let(:repository) { catalogue.resource('Nexus_repository', 'alpine-proxy') }
  let(:attributes) { repository[:attributes] }

  it { is_expected.to compile }
  it { is_expected.to contain_nexus_repository('alpine-proxy').with(ensure: 'present', format: 'alpine', type: 'proxy') }

  it 'sets the storage, the remote and the cleanup policies' do
    expect(attributes['storage']).to eq('blobStoreName' => 'alpine-proxy', 'strictContentTypeValidation' => true)
    expect(attributes['proxy']).to eq('remoteUrl' => 'https://dl-cdn.alpinelinux.org/alpine/', 'contentMaxAge' => 1440, 'metadataMaxAge' => 1440)
    expect(attributes['cleanup']).to eq('policyNames' => ['unused'])
    expect(attributes['httpClient']).to include('blocked' => false, 'autoBlock' => true, 'authentication' => nil)
    expect(attributes['routingRuleName']).to be_nil
  end

  it 'sends the signing key as a secret, never in the attributes' do
    expect(repository[:secrets]).to eq('alpineSigning' => { 'keypair' => 'rsa-key', 'passphrase' => nil })
    expect(repository.sensitive_parameters).to include(:secrets)
    expect(attributes).not_to have_key('alpineSigning')
  end

  context 'with a passphrase, credentials and a routing rule' do
    let(:params) do
      { proxy_remote_url: 'https://mirror.example.com/alpine/', alpine_signing_keypair: sensitive('rsa-key'), alpine_signing_passphrase: sensitive('phrase'),
        authentication: { 'type' => 'username', 'username' => 'reader', 'password' => 'secret' }, routing_rule: 'alpine-only' }
    end

    it 'sends the passphrase and the password as secrets too' do
      expect(attributes['httpClient']['authentication']).to eq('type' => 'username', 'username' => 'reader', 'password' => nil)
      expect(repository[:secrets]).to eq(
        'httpClient' => { 'authentication' => { 'password' => 'secret' } },
        'alpineSigning' => { 'keypair' => 'rsa-key', 'passphrase' => 'phrase' },
      )
      expect(attributes['routingRuleName']).to eq('alpine-only')
    end
  end

  context 'without a signing key' do
    let(:params) { { proxy_remote_url: 'https://dl-cdn.alpinelinux.org/alpine/' } }

    it { is_expected.to compile.and_raise_error(%r{alpine_signing_keypair}) }
  end

  context 'with the key as a plain string' do
    let(:params) { { proxy_remote_url: 'https://dl-cdn.alpinelinux.org/alpine/', alpine_signing_keypair: 'rsa-key' } }

    it { is_expected.to compile.and_raise_error(%r{alpine_signing_keypair' expects a Sensitive\[String\] value, got String}) }
  end

  context 'with the passphrase as a plain string' do
    let(:params) { { proxy_remote_url: 'https://dl-cdn.alpinelinux.org/alpine/', alpine_signing_keypair: sensitive('rsa-key'), alpine_signing_passphrase: 'phrase' } }

    it { is_expected.to compile.and_raise_error(%r{alpine_signing_passphrase' expects a value of type Undef or Sensitive}) }
  end
end
