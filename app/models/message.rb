class Message < ApplicationRecord
  belongs_to :consultation
  belongs_to :hypothesis, optional: true
  belongs_to :coping_proposal, optional: true
  has_many :confirmed_facts

  enum :role, { user: 0, assistant: 1 }, validate: true
  enum :input_type, { choice: 0, free_text: 1 }, validate: { allow_nil: true }
  enum :message_type, {
    question: 0, answer: 1, hypothesis: 2, feedback: 3,
    correction: 4, acknowledgment: 5, coping_proposal: 6, coping_response: 7
  }, validate: true

  validates :content, presence: true
  validate :role_matches_message_type
  validate :choices_are_valid
  validate :related_records_belong_to_consultation
  validate :only_one_related_record
  validate :choice_answer_was_offered

  def correctable_hypothesis
    return hypothesis if feedback?
    coping_proposal.hypothesis if coping_proposal? || coping_response?
  end

  def can_request_question?
    question? || answer? || correction? || coping_response? || (feedback? && !hypothesis.accepted?)
  end

  private

  def role_matches_message_type
    return if role.nil? || message_type.nil?

    allowed = user? ? %w[answer feedback correction coping_response] : %w[question hypothesis acknowledgment coping_proposal]
    errors.add(:message_type, "は発言者と一致しません。") unless allowed.include?(message_type)
    if user? && input_type.nil?
      errors.add(:input_type, :blank)
    elsif assistant? && input_type.present?
      errors.add(:input_type, "はAIメッセージに指定できません。")
    end
  end

  def choices_are_valid
    return if choices.nil?
    unless choices.is_a?(Array) && choices.length.between?(2, 4) && choices.all? { |choice| choice.is_a?(String) }
      errors.add(:choices, "は文字列2〜4件で入力してください。")
      return
    end

    errors.add(:choices, "に空文字は使えません。") if choices.any?(&:empty?)
    errors.add(:choices, "に空白のみの項目は使えません。") if choices.any? { |choice| choice.strip.empty? }
    errors.add(:choices, "に重複した項目は使えません。") if choices.uniq.length != choices.length
    errors.add(:choices, "は各項目50文字以内で入力してください。") if choices.any? { |choice| choice.length > 50 }
    errors.add(:choices, "は質問にのみ設定できます。") unless question?
  end

  def related_records_belong_to_consultation
    if hypothesis && hypothesis.consultation_id != consultation_id
      errors.add(:hypothesis, "は同じ相談に属している必要があります。")
    end
    if coping_proposal && coping_proposal.hypothesis&.consultation_id != consultation_id
      errors.add(:coping_proposal, "は同じ相談に属している必要があります。")
    end
  end

  def only_one_related_record
    if hypothesis_id.present? && coping_proposal_id.present?
      errors.add(:base, "仮説と対処方法は同時に指定できません。")
    end
    if %w[hypothesis feedback correction].include?(message_type) && hypothesis_id.blank?
      errors.add(:hypothesis, :blank)
    end
    if %w[coping_proposal coping_response].include?(message_type) && coping_proposal_id.blank?
      errors.add(:coping_proposal, :blank)
    end
  end

  def choice_answer_was_offered
    return unless user? && choice? && answer?

    question = consultation&.messages&.where(role: :assistant, message_type: :question)&.reorder(created_at: :desc, id: :desc)&.first
    unless question&.choices&.include?(content)
      errors.add(:content, "は直近の質問で提示された選択肢から選んでください。")
    end
  end
end
