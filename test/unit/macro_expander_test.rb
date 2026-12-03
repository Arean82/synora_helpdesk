require File.expand_path('../../test_helper', __FILE__)

class MacroExpanderTest < ActiveSupport::TestCase
  fixtures :all

  class ExpanderHost
    include MacroExpander
  end

  def setup
    @issue = Issue.find(1)
    @journal = @issue.journals.first
    @expander = ExpanderHost.new
  end

  def test_expands_issue_macros
    text = @expander.expand_macros(
      '##issue-id##|##issue-subject##|##issue-tracker##|##issue-status##',
      @issue, @journal
    )
    expected = [
      @issue.id, @issue.subject, @issue.tracker.name, @issue.status.name
    ].join('|')
    assert_equal expected, text
  end

  def test_expands_project_and_user_macros
    text = @expander.expand_macros('##project-name##|##user-login##', @issue, @journal)
    assert_equal "#{@issue.project.name}|#{@journal.user.login}", text
  end

  def test_unknown_macros_are_kept
    assert_equal '##unknown##', @expander.expand_macros('##unknown##', @issue, @journal)
  end
end
