# CODE AUDIT: AIVA Platform

**Audit Date:** 2026-05-21
**Auditor:** Senior Principal Engineer (20+ years experience)
**Status:** INITIAL ASSESSMENT - CRITICAL ISSUES IDENTIFIED

---

## 1. Executive Summary

The AIVA platform has a solid architectural foundation based on Rails 8 and a well-defined multi-tenant schema. The use of `CurrentAttributes` for tenant scoping and JWT for authentication is idiomatic and clean. However, there are **critical scalability and correctness issues** in the implementation of the AI extraction pipeline and file handling that must be addressed before the platform can handle production-level traffic.

---

## 2. High Severity Findings 🔴

### 2.1 Synchronous AI Extraction (Scalability Bottleneck)
**Location:** `app/controllers/api/v1/uploads_controller.rb`, `app/services/claude_chat_service.rb`
**Problem:** The platform performs long-running AI operations (up to 120 seconds) synchronously within the web request cycle. 
**Impact:** A few concurrent uploads will saturate all available Puma workers, leading to service-wide denial of service (DoS) for other users.
**Recommendation:** 
- Move file extraction and AI processing to background jobs (SolidQueue).
- Implement a polling or Webhook/SSE mechanism to notify the frontend when processing is complete.
- Use `ActionController::Live` for chat streaming to improve perceived performance.

### 2.2 Data Loss: Files Not Persisted to Storage
**Location:** `app/controllers/api/v1/uploads_controller.rb`
**Problem:** The controller calculates a `storage_path` and saves it to the database but **never actually moves the tempfile to that destination**.
**Impact:** The uploaded file is deleted by the OS as soon as the request ends. Any subsequent attempts to access the file will fail.
**Recommendation:** 
- Use `FileUtils.mkdir_p` and `FileUtils.cp` (or `mv`) to persist the file.
- Better yet, adopt **Active Storage** for a more robust, cloud-ready solution.

### 2.4 Chat Completion Logic Missing
**Location:** `app/services/claude_chat_service.rb`
**Problem:** The code explicitly skips the `"complete"` signal from Claude (`next if section == "complete"`).
**Impact:** Chat-based conversations can never reach the `completed` status and therefore can never be submitted to the LMS.
**Recommendation:** 
- Update `extract_and_merge_json` to transition the conversation to `completed` status when the AI signals completion.

### 2.5 Lack of Idempotency/Locking on Submission
**Location:** `app/controllers/api/v1/submissions_controller.rb`
**Problem:** Multiple rapid clicks on "Submit" will trigger multiple concurrent requests to the LMS without any database-level locking or atomic status check.
**Impact:** Duplicate partner setups in the LMS.
**Recommendation:** 
- Use `with_lock` when updating conversation status during submission.
- Implement an idempotent "submitted" state check at the very start of the `create` action.
- Update `conversation.status` to `submitted` upon success (currently missing).


### 2.3 Single Point of Failure: Database Lookups per Request
**Location:** `app/controllers/application_controller.rb`
**Problem:** `authenticate_request!` performs an `AivaSession.find_by` on every single request.
**Impact:** While secure for revocation, this adds unnecessary DB latency. 
**Recommendation:**
- Cache the session check in Redis with a short TTL (e.g., 5-10 minutes).
- Or, trust the JWT `exp` claim and only check the DB for sensitive operations or once every N minutes.

---

## 3. Medium Severity Findings 🟡

### 3.1 Silent JSON Parsing Failures
**Location:** `ClaudeChatService#extract_and_merge_json`
**Problem:** The service rescues `JSON::ParserError` and returns `nil` silently.
**Impact:** If Claude generates slightly malformed JSON, the progress is lost without any log or notification to the developer/admin.
**Recommendation:** 
- Log parsing failures via `Rails.logger.error`.
- Implement a "retry" or "fix-up" prompt for Claude if the JSON is malformed.

### 3.2 Anthropic Client Re-initialization
**Location:** `ClaudeChatService`, `ClaudeExtractionService`
**Problem:** Every call instantiates a new `Anthropic::Client`.
**Impact:** Minor overhead, but lacks connection pooling or centralized configuration.
**Recommendation:**
- Initialize the client in a dedicated initializer or singleton service.

---

## 4. Strengths & Positives ✅

- **Multi-tenancy:** Correct and safe usage of `CurrentAttributes` scoped in `ApplicationController`.
- **Schema Design:** Database constraints (`check_constraint`) and indices are well-thought-out.
- **Security:** Use of `attr_encrypted` for LMS secrets and JWT for session management.
- **Rails 8:** Leveraging modern defaults like SolidQueue and API-only mode.

---

## 5. Proposed Code Improvements (Snippets)

### Suggested Refactor: Async Extraction
```ruby
# app/controllers/api/v1/uploads_controller.rb
def create
  # ... validations ...
  uploaded_file = UploadedFile.create!(...)
  # Move file to storage
  FileUtils.mkdir_p(File.dirname(uploaded_file.full_storage_path))
  FileUtils.cp(file.path, uploaded_file.full_storage_path)

  # Process in background
  ExtractionJob.perform_later(uploaded_file.id)

  render json: { upload_id: uploaded_file.id, status: :processing }, status: :accepted
end
```

### Suggested Refactor: Resilient Auth Caching
```ruby
def authenticate_request!
  # ... token extraction ...
  session_id = payload["session_id"]
  
  # Cache session validity for 5 minutes
  is_valid = Rails.cache.fetch("session_valid_#{session_id}", expires_in: 5.minutes) do
    AivaSession.exists?(id: session_id, expires_at: Time.current..)
  end

  return render_unauthorized unless is_valid
  # ... rest of setup ...
end
```
