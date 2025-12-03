# frozen_string_literal: true

class PagesController < ApplicationController
  def home
    render inertia: 'Home' # This matches the filename 'Home.jsx'
  end

  def upload
    # Validate file presence
    unless params[:image].present?
      return redirect_to root_path, alert: 'No image file was uploaded'
    end

    uploaded_file = params[:image]
    temp_file_path = nil

    begin
      # Validate it's actually a file upload
      unless uploaded_file.respond_to?(:tempfile)
        return redirect_to root_path, alert: 'Invalid file upload'
      end

      # Generate secure temporary file path
      timestamp = Time.current.to_i
      random_token = SecureRandom.hex(8)
      original_extension = File.extname(uploaded_file.original_filename).downcase
      temp_file_path = Rails.root.join('tmp', "upload_#{timestamp}_#{random_token}#{original_extension}")

      # Ensure tmp directory exists
      FileUtils.mkdir_p(Rails.root.join('tmp'))

      # Copy uploaded file to temporary location
      FileUtils.cp(uploaded_file.tempfile.path, temp_file_path)

      # Process the image with Gemini Vision Service
      service = GeminiVisionService.new
      result = service.analyze_tracklist(temp_file_path.to_s)

      # Render success response back to React component
      render inertia: 'Home', props: {
        result: result,
        success: true,
        message: 'Tracklist analyzed successfully'
      }
    rescue GeminiVisionService::InvalidImageError => e
      Rails.logger.error("Invalid image upload: #{e.message}")
      redirect_to root_path, alert: "Invalid image: #{e.message}"
    rescue GeminiVisionService::APIError => e
      Rails.logger.error("Gemini API error: #{e.message}")
      redirect_to root_path, alert: 'Failed to analyze image. Please try again.'
    rescue GeminiVisionService::InvalidJSONError => e
      Rails.logger.error("Invalid JSON response: #{e.message}")
      redirect_to root_path, alert: 'Received invalid response from AI service. Please try again.'
    rescue StandardError => e
      Rails.logger.error("Unexpected error in upload: #{e.class.name} - #{e.message}")
      Rails.logger.error("Backtrace: #{e.backtrace&.first(10)&.join("\n")}")
      redirect_to root_path, alert: 'An unexpected error occurred. Please try again.'
    ensure
      # Always delete the temporary file, even if errors occur
      if temp_file_path && File.exist?(temp_file_path)
        begin
          File.delete(temp_file_path)
          Rails.logger.info("Deleted temporary file: #{temp_file_path}")
        rescue StandardError => cleanup_error
          Rails.logger.error("Failed to delete temp file #{temp_file_path}: #{cleanup_error.message}")
        end
      end
    end
  end
end
