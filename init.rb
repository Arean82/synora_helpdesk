require 'redmine'
$LOAD_PATH.unshift "#{File.dirname(__FILE__)}/lib"
require 'helpdesk_hooks'
require 'helpdesk_mailer'
require 'redmine_helpdesk/email_redactor'
require 'redmine_helpdesk/host_validator'
require 'redmine_helpdesk/imap_fetcher'
require 'redmine_helpdesk/journal_patch'
require 'redmine_helpdesk/mail_handler_patch'
require 'redmine_helpdesk/mailer_patch'
require 'redmine_helpdesk/public_token'
require 'redmine_helpdesk/reply_separator'
require 'redmine_helpdesk/secret'
require 'redmine_helpdesk/setting_patch'
require 'redmine_helpdesk/sla'
require 'redmine_helpdesk/smtp_tester'

Redmine::Plugin.register :redmine_helpdesk do
  name 'Redmine Enterprise Helpdesk'
  author 'Arean Narrayan'
  author_url 'https://github.com/Arean82'
  url 'https://github.com/Arean82/redmine_helpdesk'
  description 'Multi-domain enterprise helpdesk with instant inbound email, SLA tracking, canned responses, and cross-project escalation'
  version '1.1.0'
  requires_redmine :version_or_higher => '6.0.0'
  settings default: { 'default_sla_first_response' => '4', 'default_sla_resolution' => '24', 'webhook_secret' => '', 'smtp_host_allowlist' => '' }, partial: 'settings/helpdesk_settings'
  menu :project_menu, :redmine_helpdesk, { controller: 'helpdesk_inbound', action: 'dashboard' }, caption: 'Helpdesk', param: :project_id, if: Proc.new { |p| ((Setting.plugin_redmine_helpdesk || {})["project_#{p.id}"] || {})['enabled'] == '1' && User.current.allowed_to?(:view_helpdesk, p) }
  project_module :issue_tracking do
    permission :view_helpdesk, { helpdesk_inbound: [:dashboard, :reports, :contacts] }, read: true
    permission :manage_helpdesk_settings, { helpdesk_inbound: [:project_settings, :save_project_settings, :test_smtp] }
    permission :treat_user_as_supportclient, {}
  end
end

# Redmine replaces the whole serialized plugin settings hash whenever the
# plugin configuration form is saved. Helpdesk keeps its per-project
# configuration and CSAT ratings in that hash, so the setter is patched to
# preserve those reserved keys instead of dropping them.
Setting.singleton_class.prepend(RedmineHelpdesk::SettingPatch)

