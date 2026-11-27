# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::resource::repository::raw::group' do
  let(:title) { 'files' }
  let(:params) { { repositories: ['raw-hosted', 'github-releases'] } }
  let(:attributes) { catalogue.resource('Nexus_repository', 'files')[:attributes] }

  it { is_expected.to compile }
  it { is_expected.to contain_nexus_repository('files').with(ensure: 'present', format: 'raw', type: 'group') }

  it 'sets the storage, the members in order and the content disposition' do
    expect(attributes['storage']).to eq('blobStoreName' => 'files', 'strictContentTypeValidation' => true)
    expect(attributes['group']).to eq('memberNames' => ['raw-hosted', 'github-releases'])
    expect(attributes['raw']).to eq('contentDisposition' => 'ATTACHMENT')
  end

  context 'without members' do
    let(:params) { { repositories: [] } }

    it { is_expected.to compile.and_raise_error(%r{repositories}) }
  end
end
