require File.expand_path('../../test_helper', __FILE__)

class HelpdeskCsatRatingTest < ActiveSupport::TestCase
  fixtures :all

  def setup
    @issue = Issue.find(1)
  end

  def teardown
    HelpdeskCsatRating.delete_all
  end

  def test_records_and_updates_a_single_rating_per_issue
    assert HelpdeskCsatRating.record(@issue, 'happy').persisted?
    assert_equal 'happy', HelpdeskCsatRating.for_issue(@issue).rating

    HelpdeskCsatRating.record(@issue, 'unhappy')
    assert_equal 1, HelpdeskCsatRating.where(:issue_id => @issue.id).count
    assert_equal 'unhappy', HelpdeskCsatRating.for_issue(@issue).rating
  end

  def test_rejects_unknown_rating
    assert_nil HelpdeskCsatRating.record(@issue, 'meh')
  end

  def test_rejects_duplicate_rows
    HelpdeskCsatRating.create!(:issue => @issue, :rating => 'neutral')
    duplicate = HelpdeskCsatRating.new(:issue => @issue, :rating => 'happy')
    assert_not duplicate.valid?
  end
end
