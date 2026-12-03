require File.expand_path('../../test_helper', __FILE__)

class EmailRedactorTest < ActiveSupport::TestCase
  def test_redacts_a_plain_address
    assert_equal 'Mail [REDACTED_EMAIL] now',
                 RedmineHelpdesk::EmailRedactor.redact('Mail john.doe@example.com now')
  end

  def test_redacts_multiple_addresses_and_keeps_punctuation
    assert_equal '[REDACTED_EMAIL], [REDACTED_EMAIL].',
                 RedmineHelpdesk::EmailRedactor.redact('a@b.co, c.d+e@sub.example.org.')
  end

  def test_keeps_text_that_is_not_an_address
    assert_equal 'foo@bar', RedmineHelpdesk::EmailRedactor.redact('foo@bar')
    assert_equal 'a@.com', RedmineHelpdesk::EmailRedactor.redact('a@.com')
    assert_equal 'no address', RedmineHelpdesk::EmailRedactor.redact('no address')
  end

  def test_nil_input
    assert_equal '', RedmineHelpdesk::EmailRedactor.redact(nil)
  end

  def test_valid_address
    assert RedmineHelpdesk::EmailRedactor.valid_address?('john.doe@example.com')
    assert RedmineHelpdesk::EmailRedactor.valid_address?('a+tag@sub.example.co.uk')
    assert_not RedmineHelpdesk::EmailRedactor.valid_address?('john.doe@example')
    assert_not RedmineHelpdesk::EmailRedactor.valid_address?('')
    assert_not RedmineHelpdesk::EmailRedactor.valid_address?('a@.com')
    assert_not RedmineHelpdesk::EmailRedactor.valid_address?('@example.com')
  end
end
