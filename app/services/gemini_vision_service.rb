# frozen_string_literal: true

class GeminiVisionService
  class APIError < StandardError; end
  class InvalidJSONError < StandardError; end
  class InvalidImageError < StandardError; end

  SUPPORTED_FORMATS = %w[.jpg .jpeg .png .gif .webp].freeze

  def initialize
    @api_key = ENV.fetch('GEMINI_API_KEY') { raise 'GEMINI_API_KEY not set' }
  end

  # Analyzes a DJ tracklist image and extracts track information
  # @param image_path [String] Path to the image file
  # @return [Hash] Parsed tracklist data with tracks array
  # @raise [InvalidImageError] if image doesn't exist or has invalid format
  # @raise [APIError] if Gemini API call fails
  # @raise [InvalidJSONError] if response JSON is invalid
  def analyze_tracklist(image_path)
    validate_image!(image_path)

    response = call_gemini_api(image_path)
    parse_tracklist_response(response)
  rescue Gemini::Errors::RequestError => e
    # Log API request failures with details (no sensitive data)
    Rails.logger.error("Gemini API request failed: #{e.message}")
    Rails.logger.error("Request details: #{e.request.inspect}") if e.request
    raise APIError, "Gemini API request failed: #{e.message}"
  rescue Gemini::Errors::GeminiError => e
    # Catch all other Gemini-specific errors
    Rails.logger.error("Gemini error: #{e.class.name} - #{e.message}")
    raise APIError, "Gemini service error: #{e.message}"
  rescue JSON::ParserError => e
    # Log JSON parsing failures with the problematic response (sanitized)
    Rails.logger.error("JSON parsing failed: #{e.message}")
    Rails.logger.error("Response preview: #{response&.first(200)}")
    raise InvalidJSONError, "Failed to parse JSON response: #{e.message}"
  rescue StandardError => e
    # Catch-all for unexpected errors
    Rails.logger.error("Unexpected error in GeminiVisionService: #{e.class.name} - #{e.message}")
    Rails.logger.error("Backtrace: #{e.backtrace&.first(5)&.join("\n")}")
    raise APIError, "Unexpected error during tracklist analysis: #{e.message}"
  end

  private

  def validate_image!(image_path)
    raise InvalidImageError, "Image file not found: #{image_path}" unless File.exist?(image_path)

    extension = File.extname(image_path).downcase
    unless SUPPORTED_FORMATS.include?(extension)
      raise InvalidImageError, "Unsupported image format: #{extension}. Supported: #{SUPPORTED_FORMATS.join(', ')}"
    end
  end

  def call_gemini_api(image_path)
    client = Gemini.new(
      credentials: {
        service: 'generative-language-api',
        api_key: @api_key
      },
      options: { model: 'gemini-2.0-flash-exp', server_sent_events: true }
    )

    # Read and encode the image
    image_data = File.binread(image_path)
    mime_type = determine_mime_type(image_path)

    result = client.stream_generate_content({
      contents: {
        role: 'user',
        parts: [
          { text: build_prompt },
          {
            inline_data: {
              mime_type: mime_type,
              data: Base64.strict_encode64(image_data)
            }
          }
        ]
      }
    })

    # Extract text from streaming response
    extract_response_text(result)
  end

  def build_prompt
    <<~PROMPT
      You are analyzing a DJ tracklist image. This could be handwritten or printed.

      Your task is to:
      1. Identify that this is a DJ tracklist
      2. Extract all tracks with their information
      3. For each track, identify:
         - artist: The artist name
         - title: The track title
         - mix_name: The mix/remix name (if present, otherwise null)

      CRITICAL: Return ONLY valid JSON in this exact format, with no additional text, markdown formatting, or explanation:

      {
        "tracklist_identified": true,
        "total_tracks": <number>,
        "tracks": [
          {
            "artist": "Artist Name",
            "title": "Track Title",
            "mix_name": "Mix Name or null"
          }
        ]
      }

      If this is not a tracklist, return:
      {
        "tracklist_identified": false,
        "total_tracks": 0,
        "tracks": []
      }

      Return ONLY the JSON, nothing else.
    PROMPT
  end

  def determine_mime_type(image_path)
    extension = File.extname(image_path).downcase
    case extension
    when '.jpg', '.jpeg' then 'image/jpeg'
    when '.png' then 'image/png'
    when '.gif' then 'image/gif'
    when '.webp' then 'image/webp'
    else 'image/jpeg'
    end
  end

  def extract_response_text(result)
    # Gemini streaming returns events, we need to collect the text
    full_text = ''

    result.each do |event|
      next unless event.dig('candidates', 0, 'content', 'parts')

      event.dig('candidates', 0, 'content', 'parts').each do |part|
        full_text += part['text'] if part['text']
      end
    end

    full_text.strip
  end

  def parse_tracklist_response(response_text)
    # Remove any markdown code blocks if present
    cleaned_text = response_text.gsub(/```json\n?/, '').gsub(/```\n?/, '').strip

    parsed = JSON.parse(cleaned_text)

    # Validate response structure
    unless parsed.is_a?(Hash) && parsed.key?('tracks')
      raise InvalidJSONError, "Response missing required 'tracks' key"
    end

    # Convert string keys to symbols and ensure proper structure
    {
      tracklist_identified: parsed['tracklist_identified'] || false,
      total_tracks: parsed['total_tracks'] || 0,
      tracks: parse_tracks(parsed['tracks'] || [])
    }
  end

  def parse_tracks(tracks_array)
    return [] unless tracks_array.is_a?(Array)

    tracks_array.map do |track|
      {
        artist: track['artist']&.strip,
        title: track['title']&.strip,
        mix_name: track['mix_name']&.strip
      }
    end
  end
end
