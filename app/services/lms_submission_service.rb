require "json"

class LmsSubmissionService
  class GatewayError < StandardError; end

  def self.call(conversation:, session:)
    new(conversation: conversation, session: session).call
  end

  def initialize(conversation:, session:)
    @conversation = conversation
    @session = session
  end

  def call
    response = post_to_lms
    build_result(response)
  rescue Faraday::ConnectionFailed, Faraday::TimeoutError => e
    raise GatewayError, "LMS unreachable: #{e.message}"
  end

  private

  def post_to_lms
    connection.post(@session.lms_tenant.ingestion_url) do |req|
      req.headers["Authorization"] = "Bearer #{@session.lms_token}"
      req.headers["Content-Type"] = "application/json"
      req.body = @conversation.built_json
    end
  end

  def connection
    Faraday.new do |f|
      f.options.open_timeout = 5
      f.options.timeout = 30
      f.request :retry, max: 1, retry_statuses: [],
                exceptions: [Faraday::ConnectionFailed, Faraday::TimeoutError]
      f.request :json
      f.response :json, content_type: /\bjson\b/
    end
  end

  def build_result(response)
    {
      success: (200..299).cover?(response.status),
      status: response.status,
      body: parsed_body(response)
    }
  end

  def parsed_body(response)
    return response.body if response.body.is_a?(Hash) || response.body.is_a?(Array)
    return nil if response.body.nil?

    str = response.body.to_s
    return str if str.empty?

    begin
      JSON.parse(str)
    rescue JSON::ParserError
      str
    end
  end
end
