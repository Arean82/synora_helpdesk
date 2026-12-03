class BackfillHelpdeskCustomValues < ActiveRecord::Migration[5.2]
  PROJECT_FIELDS = [
    'helpdesk-first-reply',
    'helpdesk-email-footer',
    'helpdesk-sender-email',
    'helpdesk-send-to-owner-default',
    'cc-handling',
    'reopen-issues-with',
    'helpdesk-reply-separator'
  ].freeze

  ISSUE_FIELDS = ['owner-email', 'copy-to'].freeze

  def self.up
    attach_issue_fields_to_trackers
    backfill_project_values
  end

  def self.down
    # The created values are ordinary custom values; nothing to undo.
  end

  def self.attach_issue_fields_to_trackers
    ISSUE_FIELDS.each do |name|
      field = CustomField.find_by(name: name)
      next if field.nil?

      Tracker.find_each do |tracker|
        field.trackers << tracker unless field.trackers.exists?(tracker.id)
      end
    end
  end

  def self.backfill_project_values
    fields = CustomField.where(name: PROJECT_FIELDS).to_a
    return if fields.empty?

    Project.find_each do |project|
      fields.each do |field|
        next if CustomValue.where(
          customized_type: 'Project', customized_id: project.id,
          custom_field_id: field.id
        ).exists?

        value = field.default_value.to_s
        value = '0' if field.field_format == 'bool' && value.blank?
        CustomValue.create!(
          customized: project, custom_field: field, value: value
        )
      end
    end
  end
end
