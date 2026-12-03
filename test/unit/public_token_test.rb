require File.expand_path('../../test_helper', __FILE__)

class PublicTokenTest < ActiveSupport::TestCase
  fixtures :all

  def setup
    @issue = Issue.find(1)
  end

  def test_round_trip
    token = RedmineHelpdesk::PublicToken.generate(@issue)
    assert_equal @issue.id, RedmineHelpdesk::PublicToken.issue_for(token).id
  end

  def test_tampered_token_is_rejected
    token = RedmineHelpdesk::PublicToken.generate(@issue)
    assert_nil RedmineHelpdesk::PublicToken.issue_for("#{token}tampered")
  end

  def test_blank_token_is_rejected
    assert_nil RedmineHelpdesk::PublicToken.issue_for('')
    assert_nil RedmineHelpdesk::PublicToken.issue_for(nil)
  end

  def test_token_for_missing_issue_returns_nil
    issue = Issue.find(1)
    token = RedmineHelpdesk::PublicToken.generate(issue)

    Issue.where(:id => issue.id).delete_all
    assert_nil RedmineHelpdesk::PublicToken.issue_for(token)
  end
end
