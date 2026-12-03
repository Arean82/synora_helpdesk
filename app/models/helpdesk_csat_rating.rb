class HelpdeskCsatRating < ApplicationRecord
  RATINGS = %w[happy neutral unhappy].freeze

  belongs_to :issue

  validates :issue_id, presence: true, uniqueness: true
  validates :rating, presence: true, inclusion: { in: RATINGS }

  before_validation :set_created_on, on: :create

  class << self
    # Stores (or updates) the rating of a ticket. Returns nil for an unknown
    # rating.
    def record(issue, rating)
      value = rating.to_s
      return nil unless RATINGS.include?(value)

      entry = find_or_initialize_by(issue: issue)
      entry.rating = value
      entry.save
      entry
    end

    def for_issue(issue)
      find_by(issue_id: issue.id)
    end
  end

  private

  def set_created_on
    self.created_on ||= Time.zone.now
  end
end
