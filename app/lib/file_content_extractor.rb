require "pdf-reader"
require "docx"

class FileContentExtractor
  SUPPORTED_TYPES = [
    "application/pdf",
    "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
  ].freeze

  class UnsupportedFileTypeError < StandardError; end

  def self.extract(file_path, content_type)
    new(file_path, content_type).extract
  end

  def initialize(file_path, content_type)
    @file_path = file_path
    @content_type = content_type
  end

  def extract
    case @content_type
    when "application/pdf"
      extract_pdf
    when "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
      extract_docx
    else
      raise UnsupportedFileTypeError, "Unsupported file type: #{@content_type}"
    end
  end

  private

  def extract_pdf
    reader = PDF::Reader.new(@file_path)
    reader.pages.map(&:text).join("\n\n").strip
  end

  def extract_docx
    doc = Docx::Document.open(@file_path)
    doc.paragraphs.map(&:to_s).reject(&:empty?).join("\n\n").strip
  end
end
