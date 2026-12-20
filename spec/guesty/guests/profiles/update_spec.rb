RSpec.describe Guesty::Guests::Profiles::Update do
  include_context 'operations'

  let(:args) { { guest_id:, attributes: } }

  let(:guest_id) { '67deb7fde1a3acd9ac9c36b3' }
  let(:attributes) do
    {
      firstName: 'Tim',
      lastName: 'Apple',
      email: 'john.doe@example.com',
      emails: ['tim.apple@example.com'],
      phone: '+46700000000'
    }
  end

  context 'with valid arguments', vcr: { cassette_name: 'guests/profiles/update' } do
    it_behaves_like 'successful call', value_containing: -> { include(_id: '67deb7fde1a3acd9ac9c36b3', firstName: 'Tim') }
  end

  context 'when updating tags' do
    let(:endpoint) { "https://open-api.guesty.com/v1/guests-crud/#{guest_id}" }
    let(:response_body) { { _id: guest_id, tags: expected_tags } }
    let!(:update_stub) do
      stub_request(:put, endpoint)
        .with(body: { tags: expected_tags }.to_json)
        .to_return(status: 200, body: response_body.to_json, headers: { 'Content-Type' => 'application/json' })
    end

    before do
      stub_request(:get, "#{endpoint}?fields=tags")
        .to_return(status: 200, body: current_profile.to_json, headers: { 'Content-Type' => 'application/json' })
    end

    context 'when Guesty omits tags on the guest profile' do
      let(:current_profile) { { _id: guest_id } }
      let(:attributes) { { removeTags: ['blocklisted'] } }
      let(:expected_tags) { [] }

      it_behaves_like 'successful call', value_containing: -> { include(_id: '67deb7fde1a3acd9ac9c36b3', tags: []) }

      it 'sends an empty tags array' do
        result

        expect(update_stub).to have_been_requested
      end
    end

    context 'when adding a tag to a profile without tags' do
      let(:current_profile) { { _id: guest_id } }
      let(:attributes) { { addTags: ['blocklisted'] } }
      let(:expected_tags) { ['blocklisted'] }

      it_behaves_like 'successful call', value_containing: -> { include(_id: '67deb7fde1a3acd9ac9c36b3', tags: ['blocklisted']) }

      it 'sends the added tag' do
        result

        expect(update_stub).to have_been_requested
      end
    end

    context 'when merging with existing tags' do
      let(:current_profile) { { _id: guest_id, tags: %w[vip blocklisted] } }
      let(:attributes) { { addTags: %w[vip repeat], removeTags: ['blocklisted'] } }
      let(:expected_tags) { %w[vip repeat] }

      it_behaves_like 'successful call', value_containing: -> { include(_id: '67deb7fde1a3acd9ac9c36b3', tags: %w[vip repeat]) }

      it 'merges added and removed tags with the existing list' do
        result

        expect(update_stub).to have_been_requested
      end
    end
  end
end
