# Gemini Vision Service Usage Guide

## Setup

### 1. Add the gem to your Gemfile
```ruby
gem 'gemini-ai'
```

### 2. Install dependencies
```bash
bundle install
```

### 3. Set up environment variable
Add to your `.env` file:
```
GEMINI_API_KEY=your_api_key_here
```

Get your API key from: https://makersuite.google.com/app/apikey

---

## Rails Console Usage

### Basic Usage
```ruby
# Start Rails console
rails console

# Create service instance
service = GeminiVisionService.new

# Analyze a tracklist image
result = service.analyze_tracklist('/path/to/tracklist.jpg')

# Example result:
# {
#   tracklist_identified: true,
#   total_tracks: 10,
#   tracks: [
#     {
#       artist: "Daft Punk",
#       title: "One More Time",
#       mix_name: "Radio Edit"
#     },
#     {
#       artist: "The Chemical Brothers",
#       title: "Block Rockin' Beats",
#       mix_name: nil
#     }
#   ]
# }
```

### With Error Handling
```ruby
service = GeminiVisionService.new

begin
  result = service.analyze_tracklist('tracklist.png')

  if result[:tracklist_identified]
    puts "Found #{result[:total_tracks]} tracks:"
    result[:tracks].each_with_index do |track, index|
      mix_info = track[:mix_name] ? " (#{track[:mix_name]})" : ""
      puts "#{index + 1}. #{track[:artist]} - #{track[:title]}#{mix_info}"
    end
  else
    puts "This doesn't appear to be a tracklist"
  end
rescue GeminiVisionService::InvalidImageError => e
  puts "Image error: #{e.message}"
rescue GeminiVisionService::APIError => e
  puts "API error: #{e.message}"
rescue GeminiVisionService::InvalidJSONError => e
  puts "JSON parsing error: #{e.message}"
end
```

---

## Controller Usage

### Example Controller
```ruby
class TracklistsController < ApplicationController
  def create
    uploaded_file = params[:tracklist_image]

    # Save uploaded file temporarily
    temp_path = Rails.root.join('tmp', uploaded_file.original_filename)
    File.open(temp_path, 'wb') do |file|
      file.write(uploaded_file.read)
    end

    # Analyze the tracklist
    service = GeminiVisionService.new
    result = service.analyze_tracklist(temp_path)

    # Clean up temp file
    File.delete(temp_path) if File.exist?(temp_path)

    if result[:tracklist_identified]
      # Save tracks to database or return to frontend
      render json: {
        success: true,
        data: result
      }
    else
      render json: {
        success: false,
        error: 'Not a valid tracklist'
      }, status: :unprocessable_entity
    end

  rescue GeminiVisionService::APIError => e
    render json: {
      success: false,
      error: "API error: #{e.message}"
    }, status: :service_unavailable

  rescue GeminiVisionService::InvalidJSONError => e
    render json: {
      success: false,
      error: "Failed to process response"
    }, status: :internal_server_error
  end
end
```

### With Active Storage
```ruby
class TracklistsController < ApplicationController
  def create
    # Assuming you have ActiveStorage setup
    @tracklist = Tracklist.new(tracklist_params)

    if @tracklist.image.attach(params[:image])
      # Get the local path for the attached image
      image_path = ActiveStorage::Blob.service.path_for(@tracklist.image.key)

      service = GeminiVisionService.new
      result = service.analyze_tracklist(image_path)

      # Store the extracted data
      @tracklist.extracted_data = result
      @tracklist.save!

      render json: { success: true, data: result }
    else
      render json: { success: false }, status: :unprocessable_entity
    end
  end
end
```

---

## Background Job Usage

For processing large images or multiple tracklists:

```ruby
class AnalyzeTracklistJob < ApplicationJob
  queue_as :default

  def perform(tracklist_id)
    tracklist = Tracklist.find(tracklist_id)
    image_path = ActiveStorage::Blob.service.path_for(tracklist.image.key)

    service = GeminiVisionService.new
    result = service.analyze_tracklist(image_path)

    tracklist.update!(
      processed: true,
      tracks_data: result[:tracks],
      total_tracks: result[:total_tracks]
    )
  rescue StandardError => e
    tracklist.update!(
      processed: true,
      processing_error: e.message
    )
    raise
  end
end

# Usage in controller:
def create
  @tracklist = Tracklist.create!(tracklist_params)
  AnalyzeTracklistJob.perform_later(@tracklist.id)
  render json: { success: true, message: 'Processing started' }
end
```

---

## Testing

### RSpec Example
```ruby
require 'rails_helper'

RSpec.describe GeminiVisionService do
  let(:service) { described_class.new }
  let(:valid_image_path) { Rails.root.join('spec', 'fixtures', 'tracklist.jpg') }

  describe '#analyze_tracklist' do
    context 'with valid tracklist image' do
      it 'returns parsed tracklist data' do
        result = service.analyze_tracklist(valid_image_path)

        expect(result).to be_a(Hash)
        expect(result[:tracklist_identified]).to be true
        expect(result[:tracks]).to be_an(Array)
        expect(result[:tracks].first).to have_key(:artist)
        expect(result[:tracks].first).to have_key(:title)
      end
    end

    context 'with invalid image path' do
      it 'raises InvalidImageError' do
        expect {
          service.analyze_tracklist('nonexistent.jpg')
        }.to raise_error(GeminiVisionService::InvalidImageError)
      end
    end

    context 'with unsupported format' do
      it 'raises InvalidImageError' do
        expect {
          service.analyze_tracklist('file.pdf')
        }.to raise_error(GeminiVisionService::InvalidImageError, /Unsupported image format/)
      end
    end
  end
end
```

---

## Supported Image Formats
- JPG/JPEG (.jpg, .jpeg)
- PNG (.png)
- GIF (.gif)
- WebP (.webp)

---

## Error Handling

The service raises three custom exceptions:

1. **`GeminiVisionService::InvalidImageError`**
   - Image file not found
   - Unsupported image format

2. **`GeminiVisionService::APIError`**
   - Gemini API connection issues
   - API rate limiting
   - Invalid API key

3. **`GeminiVisionService::InvalidJSONError`**
   - Response is not valid JSON
   - Response missing required fields

---

## Tips & Best Practices

1. **Image Quality**: Higher resolution images produce better results
2. **File Size**: Keep images under 4MB for faster processing
3. **Caching**: Consider caching results to avoid redundant API calls
4. **Rate Limiting**: Implement rate limiting for user uploads
5. **Retry Logic**: Add retry logic for transient API failures
6. **Async Processing**: Use background jobs for processing multiple images

---

## Example Output

```ruby
{
  tracklist_identified: true,
  total_tracks: 3,
  tracks: [
    {
      artist: "Daft Punk",
      title: "Around The World",
      mix_name: "Radio Edit"
    },
    {
      artist: "Justice",
      title: "D.A.N.C.E.",
      mix_name: nil
    },
    {
      artist: "Royksopp",
      title: "Remind Me",
      mix_name: "Someone Else's Radio Mix"
    }
  ]
}
```
