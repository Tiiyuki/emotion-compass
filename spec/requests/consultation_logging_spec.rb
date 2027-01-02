require "rails_helper"
require_relative "../support/dialog_examples"

RSpec.describe "Consultation logging", type: :request do
  include_context "signed in dialog"

  def capture_logs
    output = StringIO.new
    logger = ActiveSupport::Logger.new(output)
    Rails.logger.broadcast_to(logger)
    yield
    output.string
  ensure
    Rails.logger.stop_broadcasting_to(logger)
  end

  it "filters consultation parameters and SQL binds while retaining operational logs" do
    allow(client).to receive(:generate).and_return(
      result(question: "private-question", example: "例", choices: %w[private-choice その他]),
      result(question: "次の質問", example: "例", choices: %w[はい いいえ])
    )
    logs = capture_logs do
      post consultation_answers_path(chat), params: { turn: 0, content: "private-answer" }
      post consultation_answers_path(chat), params: { turn: chat.messages.last.id, choice: "private-choice" }
      hypothesis = create(:hypothesis, consultation: chat, feedback: :accepted)
      proposal = hypothesis.coping_proposals.build
      %i[emotional problem].each do |category|
        proposal.coping_suggestions.build(category: category, title: "private-title-#{category}", content: "private-plan")
      end
      proposal.save!
      feedback = chat.messages.create!(role: :user, message_type: :feedback, input_type: :choice,
        hypothesis: hypothesis, content: "納得できる")
      post consultation_corrections_path(chat), params: { turn: feedback.id, correction: "private-correction" }
    end

    expect(chat.messages.answer.pluck(:content)).to eq(%w[private-answer private-choice])
    expect(chat.messages.correction.sole.content).to eq("private-correction")
    expect(logs).to include("Parameters:", 'INSERT INTO "messages"', 'INSERT INTO "coping_suggestions"', "[FILTERED]")
    expect(logs).not_to include("private-")
  end

  it "redacts the answer in exception logs containing an inspected message" do
    # Route this failure through Rails' exception logger instead of re-raising it to RSpec.
    config = Rails.application.env_config.merge(
      "action_dispatch.show_exceptions" => :all, "action_dispatch.show_detailed_exceptions" => false
    )
    allow(Rails.application).to receive(:env_config).and_return(config)
    allow(client).to receive(:generate) { raise "Generation failed for #{chat.messages.last.inspect}" }
    logs = capture_logs do
      post consultation_answers_path(chat), params: { turn: 0, content: "private-exception-answer" }
      expect(response).to have_http_status(:internal_server_error)
    end

    expect(logs).to include("RuntimeError", "Generation failed for #<Message")
    expect(logs).not_to include("private-exception-answer")
  end
end
