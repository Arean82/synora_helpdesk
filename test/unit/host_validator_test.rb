require File.expand_path('../../test_helper', __FILE__)

class HostValidatorTest < ActiveSupport::TestCase
  def test_detects_private_and_loopback_addresses
    %w[127.0.0.1 10.2.3.4 172.20.5.6 192.168.1.1 169.254.1.1 ::1 fd00::1].each do |address|
      assert RedmineHelpdesk::HostValidator.private_address?(address), "#{address} should be private"
    end
  end

  def test_accepts_public_addresses
    %w[8.8.8.8 1.1.1.1 2606:4700:4700::1111].each do |address|
      assert_not RedmineHelpdesk::HostValidator.private_address?(address), "#{address} should be public"
    end
  end

  def test_allowlist_is_case_insensitive_and_exact
    with_helpdesk_settings('smtp_host_allowlist' => 'SMTP.Internal.Example.com') do
      assert RedmineHelpdesk::HostValidator.allowlisted?('smtp.internal.example.com')
      assert_not RedmineHelpdesk::HostValidator.allowlisted?('other.example.com')
    end
  end

  def test_blank_host_is_not_allowed
    assert_not RedmineHelpdesk::HostValidator.allowed?('')
  end

  private

  def with_helpdesk_settings(values)
    previous = Setting.plugin_redmine_helpdesk
    Setting.plugin_redmine_helpdesk = values
    yield
  ensure
    Setting.plugin_redmine_helpdesk = previous || {}
  end
end
