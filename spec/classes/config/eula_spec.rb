# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::config::eula' do
  it { is_expected.to compile }

  it 'accepts nothing by default' do
    is_expected.to have_nexus_eula_resource_count(0)
  end

  context 'with accept' do
    let(:params) { { accept: true } }

    it { is_expected.to contain_nexus_eula('community').with(accepted: true) }
  end
end
