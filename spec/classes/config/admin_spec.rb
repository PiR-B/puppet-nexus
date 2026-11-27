# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::config::admin' do
  include ProviderHelpers

  context 'with defaults' do
    it { is_expected.to compile }

    it {
      is_expected.to contain_nexus_user('admin').with('ensure' => 'present', 'first_name' => 'Administrator', 'last_name' => 'User', 'email_address' => 'admin@example.org', 'roles' => ['nx-admin'])
    }
  end

  context 'with a password' do
    let(:params) { { password: 'plain-secret' } }

    it 'gives it as Sensitive, so that it is never shown' do
      expect(catalogue.resource('Nexus_user', 'admin').sensitive_parameters).to include(:password)
    end
  end
end
