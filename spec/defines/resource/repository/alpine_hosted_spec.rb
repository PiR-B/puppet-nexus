# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::resource::repository::alpine::hosted' do
  let(:title) { 'alpine-hosted' }
  let(:params) { {} }
  let(:repository) { catalogue.resource('Nexus_repository', 'alpine-hosted') }
  let(:attributes) { repository[:attributes] }

  it { is_expected.to compile }
  it { is_expected.to contain_nexus_repository('alpine-hosted').with(ensure: 'present', format: 'alpine', type: 'hosted') }

  it 'sets the storage, the write policy in upper case and the component' do
    expect(attributes['storage']).to eq('blobStoreName' => 'alpine-hosted', 'strictContentTypeValidation' => true, 'writePolicy' => 'ALLOW_ONCE')
    expect(attributes['cleanup']).to eq('policyNames' => [])
    expect(attributes['component']).to eq('proprietaryComponents' => true)
  end

  it 'says there is no signing key, which removes one Nexus holds' do
    expect(repository[:secrets]).to eq('alpineSigning' => nil)
    expect(repository.sensitive_parameters).to include(:secrets)
    expect(attributes).not_to have_key('alpineSigning')
  end

  context 'with a signing key and its passphrase' do
    let(:params) { { alpine_signing_keypair: sensitive('rsa-key'), alpine_signing_passphrase: sensitive('phrase'), storage_write_policy: 'allow' } }

    it 'sends them as secrets' do
      expect(repository[:secrets]).to eq('alpineSigning' => { 'keypair' => 'rsa-key', 'passphrase' => 'phrase' })
      expect(attributes['storage']['writePolicy']).to eq('ALLOW')
    end
  end

  context 'with a passphrase without a key' do
    let(:params) { { alpine_signing_passphrase: sensitive('phrase') } }

    it { is_expected.to compile.and_raise_error(%r{alpine_signing_passphrase is given without alpine_signing_keypair}) }
  end

  context 'with the key as a plain string' do
    let(:params) { { alpine_signing_keypair: 'rsa-key' } }

    it { is_expected.to compile.and_raise_error(%r{alpine_signing_keypair' expects a value of type Undef or Sensitive}) }
  end

  context 'with the passphrase as a plain string' do
    let(:params) { { alpine_signing_keypair: sensitive('rsa-key'), alpine_signing_passphrase: 'phrase' } }

    it { is_expected.to compile.and_raise_error(%r{alpine_signing_passphrase' expects a value of type Undef or Sensitive}) }
  end
end
