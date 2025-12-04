# frozen_string_literal: true

class PagesController < ApplicationController
  # ============================================================================
  # SECURITY CONFIGURATION
  # ============================================================================

  # Maximum file size: 10MB (prevents DoS attacks via large uploads)
  MAX_FILE_SIZE = 10.megabytes

  # MIME type whitelist - only allow safe image formats
  ALLOWED_MIME_TYPES = %w[
    image/jpeg
    image/png
    image/webp
  ].freeze

  # File extension whitelist - synchronized with MIME types
  ALLOWED_EXTENSIONS = %w[.jpg .jpeg .png .webp].freeze

  # ============================================================================
  # ACTIONS
  # ============================================================================

  def home
    render inertia: 'Home'
  end

  def upload
    # Initialize temporary file path tracker for cleanup
    temp_file_path = nil

    begin
      # ------------------------------------------------------------------------
      # STEP 1: VALIDATE FILE PRESENCE
      # ------------------------------------------------------------------------
      unless params[:image].present?
        Rails.logger.warn('Upload attempt with no image parameter')
        return redirect_to root_path, alert: 'No image file was uploaded'
      end

      uploaded_file = params[:image]

      # ------------------------------------------------------------------------
      # STEP 2: VALIDATE FILE OBJECT TYPE
      # ------------------------------------------------------------------------
      # Verify this is an actual uploaded file object, not a string or tampered input
      unless uploaded_file.respond_to?(:tempfile) &&
             uploaded_file.respond_to?(:original_filename) &&
             uploaded_file.respond_to?(:content_type)
        Rails.logger.warn("Invalid upload object type: #{uploaded_file.class}")
        return redirect_to root_path, alert: 'Invalid file upload format'
      end

      # ------------------------------------------------------------------------
      # STEP 3: VALIDATE FILE SIZE (DoS PREVENTION)
      # ------------------------------------------------------------------------
      file_size = uploaded_file.tempfile.size

      # Reject files larger than 10MB
      if file_size > MAX_FILE_SIZE
        Rails.logger.warn("File too large: #{file_size} bytes (max: #{MAX_FILE_SIZE} bytes)")
        return redirect_to root_path,
               alert: "File too large. Maximum allowed size is #{MAX_FILE_SIZE / 1.megabyte}MB"
      end

      # Reject empty files
      if file_size.zero?
        Rails.logger.warn('Empty file upload rejected')
        return redirect_to root_path, alert: 'Uploaded file is empty'
      end

      # ------------------------------------------------------------------------
      # STEP 4: VALIDATE MIME TYPE (FILE TYPE WHITELIST)
      # ------------------------------------------------------------------------
      content_type = uploaded_file.content_type

      unless ALLOWED_MIME_TYPES.include?(content_type)
        Rails.logger.warn("Rejected MIME type: #{content_type}")
        return redirect_to root_path,
               alert: "Invalid file type '#{content_type}'. Allowed: JPEG, PNG, WebP"
      end

      # ------------------------------------------------------------------------
      # STEP 5: VALIDATE & SANITIZE FILE EXTENSION
      # ------------------------------------------------------------------------
      # Use File.basename to strip directory traversal attempts (e.g., "../../etc/passwd")
      sanitized_filename = File.basename(uploaded_file.original_filename)
      file_extension = File.extname(sanitized_filename).downcase

      unless ALLOWED_EXTENSIONS.include?(file_extension)
        Rails.logger.warn("Rejected file extension: #{file_extension}")
        return redirect_to root_path,
               alert: "Invalid file extension '#{file_extension}'. Allowed: #{ALLOWED_EXTENSIONS.join(', ')}"
      end

      # ------------------------------------------------------------------------
      # STEP 6: GENERATE SECURE TEMPORARY FILE PATH
      # ------------------------------------------------------------------------
      # Use UUID for maximum entropy and prevent:
      # - File overwrites
      # - Race conditions
      # - Predictable filenames
      # - Directory traversal attacks
      unique_id = SecureRandom.uuid
      temp_filename = "upload_#{unique_id}#{file_extension}"
      temp_file_path = Rails.root.join('tmp', temp_filename)

      # Ensure tmp directory exists
      tmp_dir = Rails.root.join('tmp')
      FileUtils.mkdir_p(tmp_dir) unless Dir.exist?(tmp_dir)

      # ------------------------------------------------------------------------
      # STEP 7: SECURELY WRITE FILE TO TEMPORARY LOCATION
      # ------------------------------------------------------------------------
      # Use File.binwrite for binary-safe writing
      file_data = uploaded_file.tempfile.read
      uploaded_file.tempfile.rewind # Reset file pointer for potential re-reads

      File.binwrite(temp_file_path, file_data)

      # Verify file was written successfully
      unless File.exist?(temp_file_path) && File.size(temp_file_path) == file_size
        raise StandardError, 'Failed to write uploaded file to temporary location'
      end

      Rails.logger.info("Securely saved upload: #{temp_filename} (#{file_size} bytes, #{content_type})")

      # ------------------------------------------------------------------------
      # STEP 8: PROCESS IMAGE WITH GEMINI VISION SERVICE
      # ------------------------------------------------------------------------
      service = GeminiVisionService.new
      result = service.analyze_tracklist(temp_file_path.to_s)

      Rails.logger.info("Successfully analyzed tracklist: #{result[:total_tracks]} tracks found")

      # ------------------------------------------------------------------------
      # STEP 9: RENDER SUCCESS RESPONSE
      # ------------------------------------------------------------------------
      render inertia: 'Home', props: {
        result: result,
        success: true,
        message: 'Tracklist analyzed successfully'
      }

    # --------------------------------------------------------------------------
    # STEP 10: COMPREHENSIVE ERROR HANDLING
    # --------------------------------------------------------------------------
    rescue GeminiVisionService::InvalidImageError => e
      # Handle: corrupted images, unsupported formats, invalid image data
      Rails.logger.error("Invalid image upload: #{e.message}")
      redirect_to root_path, alert: "Invalid image: #{e.message}"

    rescue GeminiVisionService::APIError => e
      # Handle: Gemini API failures, network errors, rate limits, authentication issues
      Rails.logger.error("Gemini API error: #{e.message}")
      redirect_to root_path, alert: 'Failed to analyze image. The AI service is temporarily unavailable.'

    rescue GeminiVisionService::InvalidJSONError => e
      # Handle: malformed JSON responses from Gemini API
      Rails.logger.error("Invalid JSON response from Gemini: #{e.message}")
      redirect_to root_path, alert: 'Received invalid response from AI service. Please try again.'

    rescue Errno::ENOSPC => e
      # Handle: disk space exhaustion
      Rails.logger.error("Disk space exhausted: #{e.message}")
      redirect_to root_path, alert: 'Server storage is full. Please contact support.'

    rescue Errno::EACCES => e
      # Handle: file permission errors
      Rails.logger.error("File permission error: #{e.message}")
      redirect_to root_path, alert: 'Server configuration error. Please contact support.'

    rescue IOError, SystemCallError => e
      # Handle: I/O errors, file system errors
      Rails.logger.error("File system error: #{e.class.name} - #{e.message}")
      redirect_to root_path, alert: 'File processing error. Please try again.'

    rescue StandardError => e
      # Catch-all for unexpected errors
      # Log detailed information server-side for debugging
      Rails.logger.error('Unexpected error in upload controller:')
      Rails.logger.error("  Class: #{e.class.name}")
      Rails.logger.error("  Message: #{e.message}")
      Rails.logger.error("  Backtrace:\n#{e.backtrace&.first(15)&.join("\n")}")

      # Return generic, user-friendly error (never expose internal details)
      redirect_to root_path, alert: 'An unexpected error occurred. Please try again later.'

    ensure
      # ------------------------------------------------------------------------
      # STEP 11: GUARANTEED CLEANUP (CRITICAL SECURITY MEASURE)
      # ------------------------------------------------------------------------
      # This ALWAYS runs, even if:
      # - The Gemini API crashes
      # - An exception is raised
      # - A redirect/render occurs
      # Prevents disk space exhaustion and security issues from orphaned files

      if temp_file_path && File.exist?(temp_file_path)
        begin
          File.delete(temp_file_path)
          Rails.logger.info("Cleaned up temporary file: #{File.basename(temp_file_path)}")
        rescue StandardError => cleanup_error
          # Log cleanup failures but don't crash - this is a background concern
          # Alert monitoring systems if cleanup consistently fails
          Rails.logger.error("CRITICAL: Failed to delete temp file #{temp_file_path}")
          Rails.logger.error("Cleanup error: #{cleanup_error.message}")
        end
      end
    end
  end
end
