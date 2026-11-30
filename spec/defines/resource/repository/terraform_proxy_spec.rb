# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::resource::repository::terraform::proxy' do
  let(:title) { 'terraform-registry' }
  let(:params) { { proxy_remote_url: 'https://registry.terraform.io/', cleanup_policy_names: ['unused'] } }
  let(:repository) { catalogue.resource('Nexus_repository', 'terraform-registry') }
  let(:attributes) { repository[:attributes] }

  it { is_expected.to compile }
  it { is_expected.to contain_nexus_repository('terraform-registry').with(ensure: 'present', format: 'terraform', type: 'proxy') }

  it 'sets the storage, the remote and the cleanup policies' do
    expect(attributes['storage']).to eq('blobStoreName' => 'terraform-registry', 'strictContentTypeValidation' => true)
    expect(attributes['proxy']).to eq('remoteUrl' => 'https://registry.terraform.io/', 'contentMaxAge' => 1440, 'metadataMaxAge' => 1440)
    expect(attributes['cleanup']).to eq('policyNames' => ['unused'])
    expect(attributes['httpClient']).to include('blocked' => false, 'autoBlock' => true, 'authentication' => nil)
  end

  it 'has no routing rule, no secret, and leaves requireAuthentication out (Nexus keeps it false on a proxy)' do
    expect(attributes['routingRuleName']).to be_nil
    expect(attributes).not_to have_key('terraform')
    expect(repository[:secrets]).to be_nil
  end

  context 'with credentials and a routing rule' do
    let(:params) do
      { proxy_remote_url: 'https://registry.example.com/', routing_rule: 'hashicorp-only',
        authentication: sensitive({ 'type' => 'username', 'username' => 'reader', 'password' => 'secret' }) }
    end

    it 'sends the password as a secret, never compared nor shown' do
      expect(attributes['httpClient']['authentication']).to eq('type' => 'username', 'username' => 'reader', 'password' => nil)
      expect(repository[:secrets]).to eq('httpClient' => { 'authentication' => { 'password' => 'secret' } })
      expect(repository.sensitive_parameters).to include(:secrets)
      expect(attributes['routingRuleName']).to eq('hashicorp-only')
    end

    it 'sends no preemptive setting, as before' do
      expect(attributes['httpClient']['authentication']).not_to have_key('preemptive')
    end
  end

  context 'with credentials sent preemptively' do
    let(:params) do
      { proxy_remote_url: 'https://registry.example.com/', authentication_preemptive: true,
        authentication: { 'type' => 'username', 'username' => 'reader', 'password' => sensitive('secret') } }
    end

    it 'sends preemptive with the credentials, the password as a secret' do
      expect(attributes['httpClient']['authentication']).to eq('type' => 'username', 'username' => 'reader', 'password' => nil, 'preemptive' => true)
      expect(repository[:secrets]).to eq('httpClient' => { 'authentication' => { 'password' => 'secret' } })
    end
  end

  context 'with a bearer token' do
    let(:params) { { proxy_remote_url: 'https://registry.example.com/', authentication_bearer_token: sensitive('the-token') } }

    it 'sends the type in the attributes and the token as a secret, never compared nor shown' do
      expect(attributes['httpClient']['authentication']).to eq('type' => 'bearerToken')
      expect(repository[:secrets]).to eq('httpClient' => { 'authentication' => { 'bearerToken' => 'the-token' } })
      expect(repository.sensitive_parameters).to include(:secrets)
      expect(attributes.to_s).not_to include('the-token')
    end

    context 'with preemptive set' do
      let(:params) { super().merge(authentication_preemptive: false) }

      it { expect(attributes['httpClient']['authentication']).to eq('type' => 'bearerToken', 'preemptive' => false) }
    end
  end

  context 'with the bearer token as a plain string' do
    let(:params) { { proxy_remote_url: 'https://registry.example.com/', authentication_bearer_token: 'the-token' } }

    it { is_expected.to compile.and_raise_error(%r{authentication_bearer_token' expects a value of type Undef or Sensitive}) }
  end

  context 'with both credentials and a bearer token' do
    let(:params) do
      { proxy_remote_url: 'https://registry.example.com/', authentication_bearer_token: sensitive('the-token'),
        authentication: { 'type' => 'username', 'username' => 'reader', 'password' => 'secret' } }
    end

    it { is_expected.to compile.and_raise_error(%r{authentication and authentication_bearer_token are both given}) }
  end

  context 'with preemptive and no credentials' do
    let(:params) { { proxy_remote_url: 'https://registry.example.com/', authentication_preemptive: false } }

    it { is_expected.to compile.and_raise_error(%r{authentication_preemptive is given without credentials}) }
  end
end
