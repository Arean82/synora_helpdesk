require File.expand_path('../../test_helper', __FILE__)

class IssuesControllerHelpdeskTest < ActionController::TestCase
  fixtures :all

  def setup
    @controller = IssuesController.new
    @issue = Issue.find(1)
    @field = owner_field
    attach_to_all_trackers(@field)
    @issue.custom_values.create!(:custom_field => @field, :value => 'customer@example.com')
    @issue.reload
    @request.session[:user_id] = 1
  end

  def test_renders_send_to_owner_checkbox
    get :edit, :params => { :id => @issue.id }
    assert_response :success
    assert_select '#send_to_owner', 1
  end

  def test_hides_checkbox_without_owner_email
    @issue.custom_values.where(:custom_field_id => @field.id).delete_all
    @request.session[:user_id] = 1

    get :edit, :params => { :id => @issue.id }
    assert_response :success
    assert_select '#send_to_owner', 0
  end

  def test_stores_send_to_owner_on_the_journal
    assert_difference 'Journal.count' do
      put :update, :params => {
        :id => @issue.id,
        :issue => { :notes => 'Reply for the customer' },
        :send_to_owner => '1'
      }
    end
    assert Journal.order(:id).last.send_to_owner
  end

  def test_does_not_store_the_flag_when_unchecked
    assert_difference 'Journal.count' do
      put :update, :params => {
        :id => @issue.id,
        :issue => { :notes => 'Internal note' }
      }
    end
    assert_not Journal.order(:id).last.send_to_owner
  end

  private

  def owner_field
    field = IssueCustomField.find_by(:name => 'owner-email') ||
      IssueCustomField.create!(:name => 'owner-email', :field_format => 'string', :editable => true, :is_for_all => true)
    field.update_column(:is_for_all, true) unless field.is_for_all?
    field
  end

  def attach_to_all_trackers(field)
    Tracker.find_each do |tracker|
      field.trackers << tracker unless field.trackers.exists?(tracker.id)
    end
  end
end
