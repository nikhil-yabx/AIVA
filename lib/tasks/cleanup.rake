namespace :cleanup do
  desc "Run retention cleanup job manually"
  task retention: :environment do
    RetentionCleanupJob.perform_now
  end
end
