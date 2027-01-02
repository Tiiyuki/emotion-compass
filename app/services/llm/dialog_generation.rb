module Llm
  module DialogGeneration
    private

    def generate_json(consultation, instructions, **context)
      history = consultation.messages.map { |m| m.slice(:id, :hypothesis_id, :role, :message_type, :content, :choices) }
      facts = consultation.confirmed_facts.pluck(:message_id, :content).map do |message_id, content|
        { message_id: message_id, content: content }
      end
      input = [
        { role: "developer", content: instructions },
        { role: "user", content: { history: history, confirmed_facts: facts, **context }.to_json }
      ]
      response = OpenaiClient.new.generate(model: "gpt-6-luna", input: input, reasoning_effort: "low")
      parse_response(response)
    end

    def parse_response(response)
      output = response["output"]
      raise OpenaiClient::ResponseError unless response["status"] == "completed" && output.is_a?(Array)

      messages = output.reject { |item| item.is_a?(Hash) && item["type"] == "reasoning" }
      message = messages.first
      unless messages.size == 1 && message.is_a?(Hash) && message["type"] == "message" && message["role"] == "assistant"
        raise OpenaiClient::ResponseError
      end
      parts = message["content"]
      unless parts.is_a?(Array) && parts.size == 1 && parts.first.is_a?(Hash) &&
          parts.first["type"] == "output_text" && parts.first["text"].is_a?(String)
        raise OpenaiClient::ResponseError
      end
      data = JSON.parse(parts.first["text"])
      raise OpenaiClient::ResponseError unless data.is_a?(Hash)

      data
    rescue JSON::ParserError
      raise OpenaiClient::ResponseError
    end

    def valid_text?(value)
      value.is_a?(String) && value.present? && !value.include?("\u0000")
    end
  end
end
