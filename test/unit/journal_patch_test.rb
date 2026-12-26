require File.expand_path('../../test_helper', __FILE__)

class JournalPatchTest < ActiveSupport::TestCase
  fixtures :all

  def setup
    Setting.plugin_synora_helpdesk = {}
    @issue = Issue.find(1)
    @field = owner_field
    attach_to_all_trackers(@field)
    @issue.custom_values.create!(:custom_field => @field, :value => 'customer@example.com')
    @issue.reload
    Mailer.stubs(:deliver_issue_edit)
  end

  def teardown
    Setting.plugin_synora_helpdesk = {}
  end

  def test_sends_customer_mail_when_send_to_owner_is_set
    journal = create_journal(true, 'Reply for the customer')
    mail = mock('mail')
    mail.expects(:deliver).once
    HelpdeskMailer.expects(:email_to_supportclient).once.returns(mail)

    journal.send(:send_notification_with_helpdesk)
  end

  def test_does_not_send_when_send_to_owner_is_false
    journal = create_journal(false, 'Internal note')
    HelpdeskMailer.expects(:email_to_supportclient).never

    journal.send(:send_notification_with_helpdesk)
  end

  def test_does_not_send_without_notes
    journal = create_journal(true, nil)
    HelpdeskMailer.expects(:email_to_supportclient).never

    journal.send(:send_notification_with_helpdesk)
  end

  def test_missing_owner_field_is_safe
    @field.trackers.clear
    journal = create_journal(true, 'Reply')
    @issue.custom_values.where(:custom_field_id => @field.id).delete_all
    @issue.reload
    HelpdeskMailer.expects(:email_to_supportclient).never

    assert_nothing_raised { journal.send(:send_notification_with_helpdesk) }
  end

  private

  def create_journal(send_to_owner, notes)
    journal = @issue.init_journal(User.find(1), notes)
    @issue.save!
    journal.update_column(:send_to_owner, send_to_owner) if journal.persisted?
    journal.send_to_owner = send_to_owner
    journal
  end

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
