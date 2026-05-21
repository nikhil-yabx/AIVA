require "rails_helper"

RSpec.describe FileContentExtractor do
  describe "SUPPORTED_TYPES" do
    it "includes PDF and DOCX content types" do
      expect(FileContentExtractor::SUPPORTED_TYPES).to include(
        "application/pdf",
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
      )
    end
  end

  describe ".extract" do
    context "with a PDF file" do
      let(:path) { "/tmp/example.pdf" }

      it "extracts and joins page text" do
        page1 = double("Page", text: "Hello from page one")
        page2 = double("Page", text: "Second page text")
        reader = double("PDF::Reader", pages: [page1, page2])
        allow(PDF::Reader).to receive(:new).with(path).and_return(reader)

        result = described_class.extract(path, "application/pdf")
        expect(result).to eq("Hello from page one\n\nSecond page text")
      end

      it "returns an empty string for a PDF with no pages" do
        reader = double("PDF::Reader", pages: [])
        allow(PDF::Reader).to receive(:new).with(path).and_return(reader)

        result = described_class.extract(path, "application/pdf")
        expect(result).to eq("")
      end
    end

    context "with a DOCX file" do
      let(:path) { "/tmp/example.docx" }

      it "extracts and joins non-empty paragraphs" do
        p1 = double("Paragraph", to_s: "First paragraph")
        p2 = double("Paragraph", to_s: "")
        p3 = double("Paragraph", to_s: "Third paragraph")
        doc = double("Docx::Document", paragraphs: [p1, p2, p3])
        allow(Docx::Document).to receive(:open).with(path).and_return(doc)

        result = described_class.extract(
          path,
          "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        )
        expect(result).to eq("First paragraph\n\nThird paragraph")
      end
    end

    context "with an unsupported file type" do
      it "raises UnsupportedFileTypeError" do
        expect {
          described_class.extract("/tmp/foo.png", "image/png")
        }.to raise_error(FileContentExtractor::UnsupportedFileTypeError, /image\/png/)
      end
    end
  end
end
