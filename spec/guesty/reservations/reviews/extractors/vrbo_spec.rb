RSpec.describe Guesty::Reservations::Reviews::Extractors::Vrbo do
  include_context 'operations'

  let(:args) { { raw_review: } }
  let(:raw_review) { { starRatingOverall: '2' } }

  it 'retains a low score without categories' do
    expect(result.value![:scores]).to eq(rating: 2.0)
  end

  context 'with the overall score only in the list of ratings' do
    let(:raw_review) { { starRatings: [{ category: 'overall', value: '4' }] } }

    it 'uses the explicit overall entry' do
      expect(result.value![:scores]).to eq(rating: 4.0)
    end
  end

  context 'without any overall score' do
    let(:raw_review) { { starRatings: [{ category: 'location', value: '5' }] } }

    it 'does not substitute zero or a category score' do
      expect(result.value![:scores]).to eq(rating: nil, location: 5.0)
    end
  end
end
