require "rails_helper"

RSpec.describe BookingsyncApplication::Controllers::BookingsyncUniverseApiAccess::AuthorizationScope do
  subject(:authorization_scope) { described_class.new("auth" => auth) }

  describe "#application_uid" do
    context "when the response names the application of the token" do
      let(:auth) { { "account_id" => 42, "scopes" => ["public"], "application_uid" => "app-uid" } }

      it "returns that uid" do
        expect(authorization_scope.application_uid).to eq "app-uid"
      end
    end

    context "when the response has no application uid" do
      let(:auth) { { "account_id" => 42, "scopes" => ["public"] } }

      it "returns nil" do
        expect(authorization_scope.application_uid).to be_nil
      end
    end
  end
end
