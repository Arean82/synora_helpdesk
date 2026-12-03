require File.expand_path('../../test_helper', __FILE__)

class SlaTest < ActiveSupport::TestCase
  fixtures :all

  def setup
    @project = Project.find(1)
  end

  def teardown
    Setting.plugin_redmine_helpdesk = {}
  end

  def test_uses_global_defaults
    Setting.plugin_redmine_helpdesk = {
      'default_sla_resolution' => '36', 'default_sla_first_response' => '5'
    }
    assert_equal 36, RedmineHelpdesk::Sla.resolution_hours(@project)
    assert_equal 5, RedmineHelpdesk::Sla.first_response_hours(@project)
  end

  def test_project_settings_win
    Setting.plugin_redmine_helpdesk = {
      "project_#{@project.id}" => {
        'sla_resolution_hours' => 8, 'sla_first_response_hours' => 2
      }
    }
    assert_equal 8, RedmineHelpdesk::Sla.resolution_hours(@project)
    assert_equal 2, RedmineHelpdesk::Sla.first_response_hours(@project)
  end

  def test_falls_back_to_builtin_defaults
    Setting.plugin_redmine_helpdesk = {}
    assert_equal 24, RedmineHelpdesk::Sla.resolution_hours(@project)
    assert_equal 4, RedmineHelpdesk::Sla.first_response_hours(@project)
  end

  def test_hours_between
    assert_nil RedmineHelpdesk::Sla.hours_between(nil, Time.zone.now)
    assert_equal 2.5, RedmineHelpdesk::Sla.hours_between(Time.zone.now - 9000, Time.zone.now)
  end

  def test_first_response_ignores_author_and_private_notes
    issue = Issue.find(1)
    issue.journals.delete_all
    author = issue.author
    agent = User.where(:admin => true).first
    assert_not_equal author.id, agent.id

    customer = Journal.create!(:journalized => issue, :user => author, :notes => 'Customer note')
    customer.update_column(:created_on, 3.hours.ago)
    private_note = Journal.create!(:journalized => issue, :user => agent, :notes => 'Private', :private_notes => true)
    private_note.update_column(:created_on, 2.hours.ago)
    reply = Journal.create!(:journalized => issue, :user => agent, :notes => 'Agent reply')
    reply.update_column(:created_on, 1.hour.ago)

    issue.reload
    assert_equal reply.created_on.to_i, RedmineHelpdesk::Sla.first_response_at(issue).to_i
  end
end
