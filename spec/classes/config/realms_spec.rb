# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::config::realms' do
  context 'with defaults' do
    it { is_expected.to compile }
    it { is_expected.not_to contain_nexus_setting('security/realms/active') }
  end

  context 'with active realms' do
    let(:params) { { active: ['NexusAuthenticatingRealm', 'DockerToken', 'LdapRealm'] } }

    it {
      is_expected.to contain_nexus_setting('security/realms/active').with(
        attributes: ['NexusAuthenticatingRealm', 'DockerToken', 'LdapRealm'],
      )
    }
  end
end
