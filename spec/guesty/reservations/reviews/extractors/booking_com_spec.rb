RSpec.describe Guesty::Reservations::Reviews::Extractors::BookingCom do
  include_context 'operations'

  let(:args) { { raw_review: { scoring: } } }
  let(:scoring) { { review_score: '9', clean: 7.5, staff: nil } }

  it 'converts each ten-point score once, retaining a half-star overall and omitting missing categories' do
    expect(result.value!).to eq(text: { public: nil }, scores: { rating: 4.5, cleanliness: 3.75 })
  end

  context 'with a missing overall score' do
    let(:scoring) { { review_score: nil, staff: 10 } }

    it 'does not substitute zero or a category score' do
      expect(result.value![:scores]).to eq(rating: nil, staff: 5.0)
    end
  end
end
