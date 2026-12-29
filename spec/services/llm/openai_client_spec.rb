require "spec_helper"
require_relative "../../../app/services/llm/openai_client"

RSpec.describe Llm::OpenaiClient do
  let(:http) { double("Net::HTTP") }
  let(:connection) { double("HTTP connection") }
  let(:response) { Struct.new(:code, :body).new("200", '{"id":"resp_test"}') }
  let(:client) { described_class.new(api_key: "test-key", http: http) }

  before do
    allow(http).to receive(:start).and_yield(connection)
    allow(connection).to receive(:request).and_return(response)
  end

  it "sends the model and input with the configured API key" do
    expect(connection).to receive(:request) do |request|
      expect(request.path).to eq("/v1/responses")
      expect(request["Authorization"]).to eq("Bearer test-key")
      expect(request["Content-Type"]).to eq("application/json")
      expect(JSON.parse(request.body)).to eq(
        "model" => "test-model", "input" => "hello", "max_output_tokens" => 1024, "store" => false
      )
      response
    end

    result = client.generate(model: "test-model", input: "hello")

    expect(result).to eq("id" => "resp_test")
  end

  it "uses HTTPS and finite connection timeouts" do
    expect(http).to receive(:start).with(
      "api.openai.com",
      443,
      use_ssl: true,
      open_timeout: 5,
      read_timeout: 30,
      max_retries: 0
    ).and_yield(connection)

    client.generate(model: "test-model", input: "hello")
  end

  it "sends the requested output limit and reasoning effort in one request" do
    expect(connection).to receive(:request).once do |request|
      expect(JSON.parse(request.body)).to eq(
        "model" => "gpt-6-luna",
        "input" => "Reply only with OK.",
        "max_output_tokens" => 128,
        "reasoning" => { "effort" => "none" },
        "store" => false
      )
      response
    end

    client.generate(model: "gpt-6-luna", input: "Reply only with OK.", max_output_tokens: 128, reasoning_effort: "none")
  end

  it "rejects invalid output limits before connecting" do
    [ nil, 0, -1, 1.5, "128", true ].each do |limit|
      expect {
        client.generate(model: "test-model", input: "hello", max_output_tokens: limit)
      }.to raise_error(ArgumentError, "max_output_tokens must be a positive integer")
    end
    expect(http).not_to have_received(:start)
  end

  it "does not retry or retain the transport exception" do
    expect(connection).to receive(:request).once.and_raise(IOError, "private transport details")

    expect {
      client.generate(model: "test-model", input: "hello")
    }.to raise_error(described_class::RequestError, "OpenAI API request failed (IOError)") { |error|
      expect(error.cause).to be_nil
    }
    expect(http).to have_received(:start).once
  end

  it "does not retain a parser exception containing response data" do
    response.body = "private response data"

    expect {
      client.generate(model: "test-model", input: "hello")
    }.to raise_error(described_class::ResponseError, "OpenAI API returned invalid JSON") { |error|
      expect(error.cause).to be_nil
    }
  end

  it "raises a configuration error when no API key is provided" do
    expect {
      described_class.new(api_key: nil, http: http)
    }.to raise_error(Llm::OpenaiClient::ConfigurationError, /OPENAI_API_KEY/)
  end

  it "does not include the API key or transport details in request errors" do
    allow(http).to receive(:start).and_raise(SocketError, "failed using test-key")

    expect {
      client.generate(model: "test-model", input: "hello")
    }.to raise_error(Llm::OpenaiClient::RequestError) { |error|
      expect(error.message).not_to include("test-key")
      expect(error.message).to include("SocketError")
    }
  end

  it "raises a request error for an unsuccessful HTTP response" do
    response.code = "429"

    expect {
      client.generate(model: "test-model", input: "hello")
    }.to raise_error(Llm::OpenaiClient::RequestError, /HTTP 429/)
  end

  it "raises a response error when the response body is invalid JSON" do
    response.body = "not-json"

    expect {
      client.generate(model: "test-model", input: "hello")
    }.to raise_error(Llm::OpenaiClient::ResponseError, /invalid JSON/)
  end

  it "raises a response error when the response is not a JSON object" do
    response.body = "[]"

    expect {
      client.generate(model: "test-model", input: "hello")
    }.to raise_error(Llm::OpenaiClient::ResponseError, /unexpected response/)
  end

  it "raises a request error when the HTTP request times out" do
    allow(http).to receive(:start).and_raise(Net::ReadTimeout)

    expect {
      client.generate(model: "test-model", input: "hello")
    }.to raise_error(Llm::OpenaiClient::RequestError, /Net::ReadTimeout/)
  end

  it "rejects a missing model or input before making a request" do
    expect {
      client.generate(model: "", input: "hello")
    }.to raise_error(ArgumentError, "model is required")
    expect {
      client.generate(model: "test-model", input: nil)
    }.to raise_error(ArgumentError, "input is required")
    expect(http).not_to have_received(:start)
  end
end
