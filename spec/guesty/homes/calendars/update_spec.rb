RSpec.describe Guesty::Homes::Calendars::Update do
  include_context 'operations'

  let(:args) { { home_id:, start_date:, end_date:, status:, note: } }

  let(:home_id) { 'guesty-listing-123' }
  let(:start_date) { Date.new(2026, 12, 10) }
  let(:end_date) { Date.new(2026, 12, 12) }
  let(:status) { 'unavailable' }
  let(:note) { 'Boiler repair' }
  let(:endpoint) { "https://open-api.guesty.com/v1/availability-pricing/api/calendar/listings/#{home_id}" }

  context 'with valid arguments' do
    let(:expected_body) do
      {
        startDate: '2026-12-10',
        endDate: '2026-12-12',
        status: 'unavailable',
        note: 'Boiler repair'
      }
    end
    let!(:request_stub) do
      stub_request(:put, endpoint)
        .with(body: expected_body.to_json)
        .to_return(status: 200, body: { ok: true }.to_json, headers: { 'Content-Type' => 'application/json' })
    end

    before { result }

    it_behaves_like 'successful call', value: -> { { ok: true } }

    it 'sends PUT to Guesty calendar listings endpoint' do
      expect(request_stub).to have_been_requested
    end

    context 'without a note' do
      let(:args) { { home_id:, start_date:, end_date:, status: } }
      let(:expected_body) do
        {
          startDate: '2026-12-10',
          endDate: '2026-12-12',
          status: 'unavailable'
        }
      end

      it_behaves_like 'successful call', value: -> { { ok: true } }
    end

    context 'when Guesty rejects the update' do
      let!(:request_stub) do
        stub_request(:put, endpoint)
          .with(body: expected_body.to_json)
          .to_return(status: 422, body: { error: { message: 'Calendar update rejected' } }.to_json, headers: { 'Content-Type' => 'application/json' })
      end
      let(:message) { 'Calendar update rejected' }

      it_behaves_like 'failed call', failure_class: Guesty::ApiError
    end
  end

  context 'with invalid arguments' do
    context 'when home_id is blank' do
      let(:home_id) { '' }
      let(:message) { 'home_id: required' }

      it_behaves_like 'failed call', failure_class: Guesty::ArgumentError
    end

    context 'when status is invalid' do
      let(:status) { 'blocked' }
      let(:message) { 'status: invalid' }

      it_behaves_like 'failed call', failure_class: Guesty::ArgumentError
    end

    context 'when end_date is before start_date' do
      let(:end_date) { Date.new(2026, 12, 9) }
      let(:message) { 'end_date: invalid' }

      it_behaves_like 'failed call', failure_class: Guesty::ArgumentError
    end
  end
end
