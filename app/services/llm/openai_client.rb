require "json"
require "net/http"
require "openssl"
require "uri"

module Llm
  class OpenaiClient
    ENDPOINT = URI("https://api.openai.com/v1/responses")
    OPEN_TIMEOUT = 5
    READ_TIMEOUT = 30

    class Error < StandardError; end
    class ConfigurationError < Error; end
    class RequestError < Error; end
    class ResponseError < Error; end

    def initialize(api_key: ENV["OPENAI_API_KEY"], http: Net::HTTP)
      raise ConfigurationError, "OPENAI_API_KEY is not configured" if api_key.to_s.empty?

      @api_key = api_key
      @http = http
    end

    def generate(model:, input:)
      raise ArgumentError, "model is required" if model.to_s.empty?
      raise ArgumentError, "input is required" if input.nil?

      request = Net::HTTP::Post.new(ENDPOINT)
      request["Authorization"] = "Bearer #{@api_key}"
      request["Content-Type"] = "application/json"
      request.body = JSON.generate(model: model, input: input)

      response = @http.start(
        ENDPOINT.host,
        ENDPOINT.port,
        use_ssl: true,
        open_timeout: OPEN_TIMEOUT,
        read_timeout: READ_TIMEOUT
      ) { |connection| connection.request(request) }

      status = response.code.to_i
      raise RequestError, "OpenAI API returned HTTP #{status}" unless (200..299).cover?(status)

      parsed_response = JSON.parse(response.body)
      raise ResponseError, "OpenAI API returned an unexpected response" unless parsed_response.is_a?(Hash)

      parsed_response
    rescue JSON::ParserError
      raise ResponseError, "OpenAI API returned invalid JSON"
    rescue Net::HTTPError, Timeout::Error, SocketError, SystemCallError, IOError, OpenSSL::SSL::SSLError => error
      raise RequestError, "OpenAI API request failed (#{error.class})"
    end
  end
end
