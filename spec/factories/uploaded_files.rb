FactoryBot.define do
  factory :uploaded_file do
    association :conversation
    original_filename { "partner_setup.pdf" }
    content_type      { "application/pdf" }
    file_size         { 204_800 }
    storage_path      { Rails.root.join("tmp/uploads/#{SecureRandom.uuid}.pdf").to_s }
    processed         { false }
  end
end
