# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::resource::repository::terraform::hosted' do
  let(:title) { 'terraform-hosted' }
  let(:params) { { terraform_signing_keypair: sensitive('pgp-key'), cleanup_policy_names: ['unused'] } }
  let(:repository) { catalogue.resource('Nexus_repository', 'terraform-hosted') }
  let(:attributes) { repository[:attributes] }

  it { is_expected.to compile }
  it { is_expected.to contain_nexus_repository('terraform-hosted').with(ensure: 'present', format: 'terraform', type: 'hosted') }

  it 'sets the storage, the write policy and the cleanup policies' do
    expect(attributes['storage']).to eq('blobStoreName' => 'terraform-hosted', 'strictContentTypeValidation' => true, 'writePolicy' => 'ALLOW_ONCE')
    expect(attributes['cleanup']).to eq('policyNames' => ['unused'])
  end

  it 'sends the signing key as a secret, never in the attributes' do
    expect(repository[:secrets]).to eq('terraformSigning' => { 'keypair' => 'pgp-key', 'passphrase' => nil })
    expect(repository.sensitive_parameters).to include(:secrets)
    expect(attributes).not_to have_key('terraformSigning')
  end

  context 'with a passphrase' do
    let(:params) { { terraform_signing_keypair: sensitive('pgp-key'), terraform_signing_passphrase: sensitive('phrase') } }

    it { expect(repository[:secrets]).to eq('terraformSigning' => { 'keypair' => 'pgp-key', 'passphrase' => 'phrase' }) }
  end

  context 'without a signing key' do
    let(:params) { {} }

    it { is_expected.to compile.and_raise_error(%r{terraform_signing_keypair}) }
  end

  context 'with the key as a plain string' do
    let(:params) { { terraform_signing_keypair: 'pgp-key' } }

    it { is_expected.to compile.and_raise_error(%r{terraform_signing_keypair' expects a Sensitive\[String\] value, got String}) }
  end

  context 'with the passphrase as a plain string' do
    let(:params) { { terraform_signing_keypair: sensitive('pgp-key'), terraform_signing_passphrase: 'phrase' } }

    it { is_expected.to compile.and_raise_error(%r{terraform_signing_passphrase' expects a value of type Undef or Sensitive}) }
  end
end
