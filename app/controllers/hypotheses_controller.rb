class HypothesesController < ConsultationActionsController
  def create
    with_current_turn do |latest|
      return head :conflict unless latest&.correction? || ((latest&.question? || latest&.answer?) && @consultation.messages.answer.exists?)

      content = Llm::HypothesisGenerator.new.call(@consultation)
      hypothesis = @consultation.hypotheses.create!(content: content)
      @consultation.messages.create!(role: :assistant, message_type: :hypothesis, hypothesis: hypothesis, content: content)
      redirect_to @consultation, status: :see_other
    end
  rescue Llm::OpenaiClient::Error
    redirect_to @consultation, status: :see_other, alert: "仮説を生成できませんでした。時間をおいて再度お試しください。"
  end
end
