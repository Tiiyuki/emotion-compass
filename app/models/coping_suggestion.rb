class CopingSuggestion < ApplicationRecord
  belongs_to :coping_proposal

  enum :category, { emotional: 0, problem: 1 }, validate: true

  validates :title, :content, presence: true
  validates :selected, inclusion: { in: [ true, false ] }
  validate :selection_matches_proposal
  validate :candidate_limit, on: :create
  attr_readonly :coping_proposal_id

  private

  def candidate_limit
    return unless coping_proposal&.persisted?

    errors.add(:base, "候補は3件までです。") if coping_proposal.coping_suggestions.count >= 3
  end

  def selection_matches_proposal
    if selected_in_database && !selected? && coping_proposal&.response_try?
      errors.add(:selected, "は試す回答に必要です。")
    end
    errors.add(:selected, "は試す場合のみ選択できます。") if selected? && !coping_proposal&.response_try?
  end
end
