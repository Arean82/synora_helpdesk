class HelpdeskHooks < Redmine::Hook::ViewListener
  render_on :view_issues_show_details_bottom, :partial => 'helpdesk/issue_sla_and_canned'

  # Persists the "send reply to customer" choice made in the issue form on the
  # journal that is about to be saved. Without this the checkbox was rendered
  # but the value was never stored, so no customer e-mail was ever sent.
  def controller_issues_edit_before_save(context = {})
    issue = context[:issue]
    journal = context[:journal]
    params = context[:params]
    return '' unless issue && journal && params

    journal.send_to_owner = truthy?(params[:send_to_owner])
    ''
  end

  # Show send-to-owner checkbox on issue edit when owner-email custom field is present
  def view_issues_form_details_bottom(context = {})
    issue = context[:issue]
    return '' unless issue && issue.project

    field = CustomField.find_by(name: 'owner-email')
    return '' unless field

    owner_email = issue.custom_value_for(field)&.value
    return '' if owner_email.blank?

    checked = send_to_owner_default?(issue.project)
    checkbox = check_box_tag('send_to_owner', '1', checked)
    "<p><label>#{l(:label_send_to_owner, default: 'Send reply to customer')}</label>#{checkbox}</p>".html_safe
  end

  private

  def truthy?(value)
    value == true || %w[1 true yes].include?(value.to_s.downcase)
  end

  # Project custom field "helpdesk-send-to-owner-default" pre-checks the box.
  def send_to_owner_default?(project)
    field = CustomField.find_by(name: 'helpdesk-send-to-owner-default')
    return false if field.nil?

    project.custom_value_for(field)&.value.to_s == '1'
  end
end
