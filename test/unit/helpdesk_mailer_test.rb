require File.expand_path('../../test_helper', __FILE__)

class HelpdeskMailerTest < ActiveSupport::TestCase
  fixtures :all

  def setup
    @issue = Issue.find(1)
  end

  def teardown
    Setting.plugin_redmine_helpdesk = {}
  end

  def test_uses_project_sender_and_reply_to
    Setting.plugin_redmine_helpdesk = {
      "project_#{@issue.project_id}" => {
        'enabled' => '1',
        'sender_email' => 'support@example.com',
        'reply_to' => 'replies@example.com'
      }
    }

    message = mail_for('Hello customer')
    assert_equal ['support@example.com'], Array(message.from)
    assert_equal ['replies@example.com'], Array(message.reply_to)
    assert_equal ['customer@example.com'], Array(message.to)
    assert_includes message.subject, @issue.subject
    assert_includes message.body.to_s, 'Hello customer'
  end

  def test_falls_back_to_mail_from_without_project_config
    Setting.plugin_redmine_helpdesk = {}
    message = mail_for('Hello')
    assert_equal [Setting.mail_from], Array(message.from)
  end

  def test_subject_can_be_overridden
    Setting.plugin_redmine_helpdesk = {}
    message = mail_for('Hello', :subject => "Ticket ##{@issue.id} received")
    assert_equal "Ticket ##{@issue.id} received", message.subject
  end

  private

  def mail_for(text, extra = {})
    parameters = { :recipient => 'customer@example.com', :text => text }.merge(extra)
    HelpdeskMailer.email_to_supportclient(@issue, parameters).message
  end
end
