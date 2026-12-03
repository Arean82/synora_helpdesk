module RedmineHelpdesk
  # Resolves the SLA targets for a project, falling back to the global plugin
  # defaults, and measures the first agent response of a ticket.
  module Sla
    DEFAULT_FIRST_RESPONSE_HOURS = 4
    DEFAULT_RESOLUTION_HOURS = 24

    class << self
      def project_config(project)
        (Setting.plugin_redmine_helpdesk || {})["project_#{project.id}"] || {}
      end

      def resolution_hours(project)
        positive_hours(project_config(project)['sla_resolution_hours']) ||
          global_default('default_sla_resolution', DEFAULT_RESOLUTION_HOURS)
      end

      def first_response_hours(project)
        positive_hours(project_config(project)['sla_first_response_hours']) ||
          global_default('default_sla_first_response', DEFAULT_FIRST_RESPONSE_HOURS)
      end

      # Creation time of the first public note written by somebody other than
      # the ticket author. Returns nil while no agent has answered.
      def first_response_at(issue)
        journal = issue.journals.reorder(:created_on).detect do |entry|
          entry.notes.present? && !entry.private_notes? && entry.user_id != issue.author_id
        end
        journal&.created_on
      end

      def hours_between(from, to)
        return nil if from.nil? || to.nil?

        ((to - from) / 3600.0).round(1)
      end

      private

      def positive_hours(value)
        hours = value.to_i
        hours.positive? ? hours : nil
      end

      def global_default(key, fallback)
        hours = (Setting.plugin_redmine_helpdesk || {})[key].to_i
        hours.positive? ? hours : fallback
      end
    end
  end
end
