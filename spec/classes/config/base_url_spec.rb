# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::config::base_url' do
  it 'manages nothing by default' do
    is_expected.to have_nexus_capability_resource_count(0)
  end

  context 'with a url' do
    let(:params) { { url: 'https://nexus.example.com' } }

    it { is_expected.to contain_nexus_capability('baseurl').with(properties: { 'url' => 'https://nexus.example.com' }) }
  end
end
