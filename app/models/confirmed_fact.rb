class ConfirmedFact < ApplicationRecord
  belongs_to :message

  attr_accessor :consultation_context

  validates :content, presence: true
  validate :message_is_from_user
  validate :message_matches_consultation

  def self.register_for(consultation:, content:, message:)
    create(content:, message:, consultation_context: consultation)
  end

  def correct_for!(consultation:, content:, message:)
    self.consultation_context = consultation
    update!(content:, message:)
  end

  private

  def message_is_from_user
    return if message.nil? || message.user?

    errors.add(:message, "は利用者のメッセージである必要があります。")
  end

  def message_matches_consultation
    return if message.nil?

    if new_record? && consultation_context.nil?
      errors.add(:consultation_context, "を指定してください。")
      return
    end

    if consultation_context && message.consultation_id != consultation_context.id
      errors.add(:message, "は指定した相談に属している必要があります。")
    end

    return unless persisted? && will_save_change_to_message_id?

    previous_message = Message.find_by(id: message_id_in_database)
    return if previous_message&.consultation_id == message.consultation_id

    errors.add(:message, "訂正時も同じ相談のメッセージを指定してください。")
  end
end
