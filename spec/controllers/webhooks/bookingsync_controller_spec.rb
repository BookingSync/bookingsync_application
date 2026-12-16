require 'rails_helper'

describe Webhooks::BookingsyncController do
  def with_webhook_secret(value)
    previous = ENV.fetch("BOOKINGSYNC_WEBHOOK_SECRET", nil)
    ENV["BOOKINGSYNC_WEBHOOK_SECRET"] = value
    yield
  ensure
    ENV["BOOKINGSYNC_WEBHOOK_SECRET"] = previous
  end

  # Ignore any BOOKINGSYNC_WEBHOOK_SECRET from the shell or .env; contexts below override it.
  around { |example| with_webhook_secret(nil) { example.run } }

  before do
    @request.env['HTTPS'] = 'on'
    ENV["BOOKINGSYNC_APP_SECRET"] = "36ed189dd28fd9576d7745c74fac7d4c1bfa03da37d6e5d7a667b67f6e8d16ed"
  end

  context "old signature match" do
    before { @request.headers["X-Content-Signature"] = "9141f44bfaa6a41812e4e9655ffd02d3c927ac5e" }

    it "responses with status 200" do
      post :everything, body: "foo"
      expect(response).to be_ok
    end
  end

  context "new signature match" do
    before { @request.headers["X-Content-Signature"] = "2ef33a9deaefe9a6ad0226c8c9db272ca126f10b" }

    it "responses with status 200" do
      post :everything, body: "foo"
      expect(response).to be_ok
    end
  end

  context "none signature match" do
    before { @request.headers["X-Content-Signature"] = "e42951a4561cf14ffc97def80429542daba31ea6" }

    it "responses with unprocessable_entity status" do
      post :everything, body: "foo"
      expect(response.status).to eq 422
    end
  end

  context "when BOOKINGSYNC_WEBHOOK_SECRET is set" do
    let(:webhook_secret) { "separate-webhook-signing-key" }
    let(:app_secret) { ENV.fetch("BOOKINGSYNC_APP_SECRET") }

    def signature(key, payload)
      OpenSSL::HMAC.hexdigest(OpenSSL::Digest.new("sha1"), key, payload)
    end

    around { |example| with_webhook_secret(webhook_secret) { example.run } }

    it "accepts the old signature made with the webhook secret" do
      @request.headers["X-Content-Signature"] = signature(webhook_secret, Base64.encode64("foo"))
      post :everything, body: "foo"
      expect(response).to be_ok
    end

    it "accepts the new signature made with the webhook secret" do
      @request.headers["X-Content-Signature"] = signature(webhook_secret, Base64.strict_encode64("foo"))
      post :everything, body: "foo"
      expect(response).to be_ok
    end

    it "rejects a signature made with the client secret" do
      @request.headers["X-Content-Signature"] = signature(app_secret, Base64.strict_encode64("foo"))
      post :everything, body: "foo"
      expect(response.status).to eq 422
    end
  end

  context "when BOOKINGSYNC_WEBHOOK_SECRET is blank" do
    around { |example| with_webhook_secret("") { example.run } }

    it "falls back to the client secret" do
      @request.headers["X-Content-Signature"] = "2ef33a9deaefe9a6ad0226c8c9db272ca126f10b"
      post :everything, body: "foo"
      expect(response).to be_ok
    end
  end
end
