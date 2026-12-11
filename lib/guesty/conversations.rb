module Guesty
  module Conversations
    CHANNELS = {
      'airbnb2' => 'airbnb',
      'bookingCom' => 'booking_com'
    }.freeze #: ::Hash[::String, ::String]
    VERSION_SUFFIX = /\d+\z/ #: ::Regexp
    GUESTY_S3_HTTP = %r{\Ahttp://guesty\.s3\.amazonaws\.com/}i #: ::Regexp
    GUESTY_S3_HTTPS = 'https://guesty.s3.amazonaws.com/'.freeze #: ::String

    # @rbs (::String module_type) -> ::String
    def self.channel(module_type)
      CHANNELS.fetch(module_type) { module_type.sub(VERSION_SUFFIX, '') }
    end

    # @rbs (::String url) -> ::String
    def self.normalize_attachment_url(url)
      url.sub(GUESTY_S3_HTTP, GUESTY_S3_HTTPS)
    end

    # @rbs (untyped conversation) -> ::Hash[::Symbol, untyped]
    def self.summary(conversation)
      { id: conversation.fetch(:_id), reservations: Reservations.from_conversation(conversation) }
    end
  end
end
