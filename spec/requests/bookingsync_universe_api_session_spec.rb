require "rails_helper"
require "webmock/rspec"

class Api::TokenSessionProbeController < BookingsyncApplication::Api::BaseController
  include BookingsyncApplication::Controllers::BookingsyncUniverseApiAccess

  before_action -> { bookingsync_universe_authorize_request! :clients_write }, only: :scoped

  def show
    render json: { account_id: current_account&.synced_id }
  end

  def scoped
    head 200
  end
end

class AdminSessionProbeController < ApplicationController
  before_action :authenticate_account!

  def show
    render plain: "admin for account #{current_account.synced_id}"
  end
end

# Stands in for the OAuth callback, which signs in through account_authorized.
class OauthSignInProbeController < ApplicationController
  def create
    account_authorized(Account.find_by!(synced_id: params[:synced_id]))
    head 200
  end
end

RSpec.describe "BookingSync Universe API token and the session cookie", type: :request do
  before do
    Rails.application.routes.draw do
      namespace :api do
        get "/token_session_probe" => "token_session_probe#show"
        get "/token_session_probe/scoped" => "token_session_probe#scoped"
      end
      get "/admin_session_probe" => "admin_session_probe#show"
      get "/oauth_sign_in_probe/:synced_id" => "oauth_sign_in_probe#create"
    end

    https!
    create(:account, synced_id: 1)
    stub_request(:get, "#{ENV.fetch('BOOKINGSYNC_URL')}/api/v3/auth").
      with(headers: { "Authorization" => "Bearer #{token}" }).
      to_return(status: core_status, body: core_body, headers: { "Content-Type" => "application/json" })
  end

  after do
    Rails.application.reload_routes!
  end

  let(:token) { SecureRandom.hex(32) }
  let(:token_request) do
    get "/api/token_session_probe", headers: { "Authorization" => "Bearer #{token}" }
  end
  let(:admin_request) { get "/admin_session_probe" }

  context "when Core accepts the token" do
    let(:core_status) { 200 }
    let(:core_body) do
      {
        auth: { account_id: 1, accounts_user_id: 2, user_id: 3, scopes: ["bookings_read"] }
      }.to_json
    end

    it "authenticates the token request as the token's account" do
      token_request

      expect(response).to have_http_status(200)
      expect(response.parsed_body).to eq("account_id" => 1)
    end

    it "does not send a session cookie" do
      token_request

      expect(response.headers["Set-Cookie"]).to be_blank
    end

    it "does not let a later request without the token into the admin pages" do
      token_request
      admin_request

      expect(response.body).not_to include("admin for account")
      expect(response.body).to include("/auth/bookingsync")
    end

    context "when the endpoint requires a scope the token lacks" do
      let(:token_request) do
        get "/api/token_session_probe/scoped", headers: { "Authorization" => "Bearer #{token}" }
      end

      it "returns 403 and does not send a session cookie" do
        token_request

        expect(response).to have_http_status(403)
        expect(response.parsed_body).to eq("errors" => [{ "code" => "forbidden" }])
        expect(response.headers["Set-Cookie"]).to be_blank
      end
    end

    context "when the browser already has an OAuth session for another account" do
      before do
        create(:account, synced_id: 2)
        get "/oauth_sign_in_probe/2"
      end

      it "serves the token request as the token's account and keeps the OAuth session unchanged" do
        token_request

        expect(response).to have_http_status(200)
        expect(response.parsed_body).to eq("account_id" => 1)

        admin_request

        expect(response.body).to eq("admin for account 2")
      end
    end
  end

  context "when Core rejects the token" do
    let(:core_status) { 401 }
    let(:core_body) { { errors: [{ code: "unauthorized" }] }.to_json }

    it "returns Core's response and does not send a session cookie" do
      token_request

      expect(response).to have_http_status(401)
      expect(response.headers["Set-Cookie"]).to be_blank
    end
  end
end
