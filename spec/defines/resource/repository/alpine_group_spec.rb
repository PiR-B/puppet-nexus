# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::resource::repository::alpine::group' do
  let(:title) { 'alpine' }
  let(:params) { { repositories: ['alpine-hosted', 'alpine-proxy'], alpine_signing_keypair: sensitive('rsa-key') } }
  let(:repository) { catalogue.resource('Nexus_repository', 'alpine') }
  let(:attributes) { repository[:attributes] }

  it { is_expected.to compile }
  it { is_expected.to contain_nexus_repository('alpine').with(ensure: 'present', format: 'alpine', type: 'group') }

  it 'sets the storage and the members in order' do
    expect(attributes['storage']).to eq('blobStoreName' => 'alpine', 'strictContentTypeValidation' => true)
    expect(attributes['group']).to eq('memberNames' => ['alpine-hosted', 'alpine-proxy'])
  end

  it 'sends the signing key as a secret, never in the attributes' do
    expect(repository[:secrets]).to eq('alpineSigning' => { 'keypair' => 'rsa-key', 'passphrase' => nil })
    expect(repository.sensitive_parameters).to include(:secrets)
    expect(attributes).not_to have_key('alpineSigning')
  end

  context 'without members' do
    let(:params) { { repositories: [], alpine_signing_keypair: sensitive('rsa-key') } }

    it { is_expected.to compile.and_raise_error(%r{repositories}) }
  end

  context 'without a signing key' do
    let(:params) { { repositories: ['alpine-proxy'] } }

    it { is_expected.to compile.and_raise_error(%r{alpine_signing_keypair}) }
  end

  context 'with the key as a plain string' do
    let(:params) { { repositories: ['alpine-proxy'], alpine_signing_keypair: 'rsa-key' } }

    it { is_expected.to compile.and_raise_error(%r{alpine_signing_keypair' expects a Sensitive\[String\] value, got String}) }
  end

  context 'with the passphrase as a plain string' do
    let(:params) { { repositories: ['alpine-proxy'], alpine_signing_keypair: sensitive('rsa-key'), alpine_signing_passphrase: 'phrase' } }

    it { is_expected.to compile.and_raise_error(%r{alpine_signing_passphrase' expects a value of type Undef or Sensitive}) }
  end
end
