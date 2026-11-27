# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::digest' do
  it { is_expected.to run.with_params('abc').and_return('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad') }
  it { is_expected.to run.with_params(sensitive('abc')).and_return('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad') }
end
