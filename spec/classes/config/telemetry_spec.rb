# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::config::telemetry' do
  it 'acknowledges nothing by default' do
    is_expected.to have_nexus_telemetry_acknowledgement_resource_count(0)
  end

  context 'with acknowledge' do
    let(:params) { { acknowledge: true } }

    it { is_expected.to contain_nexus_telemetry_acknowledgement('mandatory').with(acknowledged: true) }
  end
end
