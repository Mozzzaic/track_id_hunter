# frozen_string_literal: true

namespace :gemini do
  desc 'Test Gemini Vision Service with a sample image'
  task :test_vision, [:image_path] => :environment do |_t, args|
    if args[:image_path].blank?
      puts 'Usage: rails gemini:test_vision[/path/to/image.jpg]'
      exit 1
    end

    image_path = args[:image_path]
    puts "Analyzing tracklist image: #{image_path}"
    puts '-' * 80

    service = GeminiVisionService.new
    result = service.analyze_tracklist(image_path)

    if result[:tracklist_identified]
      puts "✓ Tracklist identified!"
      puts "Total tracks found: #{result[:total_tracks]}"
      puts "\nTracks:"
      puts '-' * 80

      result[:tracks].each_with_index do |track, index|
        mix_info = track[:mix_name] ? " (#{track[:mix_name]})" : ''
        puts "#{index + 1}. #{track[:artist]} - #{track[:title]}#{mix_info}"
      end
    else
      puts '✗ This does not appear to be a tracklist'
    end

    puts '-' * 80
    puts "\nRaw result:"
    puts result.inspect
  rescue GeminiVisionService::InvalidImageError => e
    puts "✗ Image Error: #{e.message}"
    exit 1
  rescue GeminiVisionService::APIError => e
    puts "✗ API Error: #{e.message}"
    puts 'Check your GEMINI_API_KEY environment variable'
    exit 1
  rescue GeminiVisionService::InvalidJSONError => e
    puts "✗ JSON Parsing Error: #{e.message}"
    exit 1
  end
end
