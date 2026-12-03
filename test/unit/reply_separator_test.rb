require File.expand_path('../../test_helper', __FILE__)

class ReplySeparatorTest < ActiveSupport::TestCase
  MARKER = '-- Reply above this line --'.freeze

  def test_cuts_quoted_history
    text = "Thanks!\n\n#{MARKER}\nOlder message"
    assert_equal 'Thanks!', RedmineHelpdesk::ReplySeparator.strip(text, MARKER)
  end

  def test_without_marker_returns_text
    assert_equal 'plain', RedmineHelpdesk::ReplySeparator.strip('plain', MARKER)
  end

  def test_empty_marker_returns_text
    assert_equal 'abc', RedmineHelpdesk::ReplySeparator.strip('abc', '')
  end

  def test_nil_text
    assert_nil RedmineHelpdesk::ReplySeparator.strip(nil, MARKER)
  end
end
