# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::resource::repository::terraform::group' do
  let(:title) { 'terraform' }
  let(:params) { { repositories: ['terraform-hosted', 'terraform-registry'] } }
  let(:attributes) { catalogue.resource('Nexus_repository', 'terraform')[:attributes] }

  it { is_expected.to compile }
  it { is_expected.to contain_nexus_repository('terraform').with(ensure: 'present', format: 'terraform', type: 'group') }

  it 'sets the storage, the members in order and no login required' do
    expect(attributes['storage']).to eq('blobStoreName' => 'terraform', 'strictContentTypeValidation' => true)
    expect(attributes['group']).to eq('memberNames' => ['terraform-hosted', 'terraform-registry'])
    expect(attributes['terraform']).to eq('requireAuthentication' => false)
  end

  context 'with a login required' do
    let(:params) { { repositories: ['terraform-registry'], terraform_require_authentication: true } }

    it { expect(attributes['terraform']).to eq('requireAuthentication' => true) }
  end

  context 'without members' do
    let(:params) { { repositories: [] } }

    it { is_expected.to compile.and_raise_error(%r{repositories}) }
  end
end
