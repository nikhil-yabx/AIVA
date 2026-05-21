class IngestionSchemaValidator
  REQUIRED_TOP_LEVEL = %w[partner disburse_wallet collection_wallet products funding_sources].freeze

  REQUIRED_PARTNER_FIELDS = %w[
    name country set_currency_manually enable_kyc
    excise_fee_type excise_fee vat_fee_type vat_fee
    display_name file_storage_service
  ].freeze

  REQUIRED_WALLET_FIELDS = %w[name mno_type msisdn pin].freeze

  REQUIRED_PRODUCT_FIELDS = %w[product_type name product_variant].freeze

  REQUIRED_PRODUCT_VARIANT_FIELDS = %w[
    name min_loan_amount max_loan_amount
    balance_round_off_type loan_duration duration_unit
  ].freeze

  REQUIRED_FUNDING_SOURCE_FIELDS = %w[
    description required_rate_of_return product_name
  ].freeze

  def self.validate(json)
    new(json).validate
  end

  def initialize(json)
    @json = json.is_a?(Hash) ? json.with_indifferent_access : {}
    @missing_fields = []
    @errors = []
  end

  def validate
    check_top_level
    check_partner       if @json.key?("partner")
    check_wallet("disburse_wallet")   if @json.key?("disburse_wallet")
    check_wallet("collection_wallet") if @json.key?("collection_wallet")
    check_products      if @json.key?("products")
    check_funding       if @json.key?("funding_sources")

    {
      valid: @missing_fields.empty? && @errors.empty?,
      missing_fields: @missing_fields,
      errors: @errors
    }
  end

  private

  def check_top_level
    REQUIRED_TOP_LEVEL.each do |key|
      @missing_fields << key unless @json.key?(key)
    end
  end

  def check_partner
    section = @json["partner"]
    unless section.is_a?(Hash)
      @errors << "partner must be a hash"
      return
    end
    section = section.with_indifferent_access
    REQUIRED_PARTNER_FIELDS.each do |field|
      @missing_fields << "partner.#{field}" unless section.key?(field)
    end
  end

  def check_wallet(name)
    section = @json[name]
    unless section.is_a?(Hash)
      @errors << "#{name} must be a hash"
      return
    end
    section = section.with_indifferent_access
    REQUIRED_WALLET_FIELDS.each do |field|
      @missing_fields << "#{name}.#{field}" unless section.key?(field)
    end
  end

  def check_products
    products = @json["products"]
    unless products.is_a?(Array) && !products.empty?
      @errors << "products must be a non-empty array"
      return
    end
    products.each_with_index do |product, i|
      unless product.is_a?(Hash)
        @errors << "products[#{i}] must be a hash"
        next
      end
      product = product.with_indifferent_access
      REQUIRED_PRODUCT_FIELDS.each do |field|
        @missing_fields << "products[#{i}].#{field}" unless product.key?(field)
      end
      check_product_variants(product, i) if product.key?("product_variant")
    end
  end

  def check_product_variants(product, product_index)
    variants = product["product_variant"]
    unless variants.is_a?(Array) && !variants.empty?
      @errors << "products[#{product_index}].product_variant must be a non-empty array"
      return
    end
    variants.each_with_index do |variant, j|
      unless variant.is_a?(Hash)
        @errors << "products[#{product_index}].product_variant[#{j}] must be a hash"
        next
      end
      variant = variant.with_indifferent_access
      REQUIRED_PRODUCT_VARIANT_FIELDS.each do |field|
        @missing_fields << "products[#{product_index}].product_variant[#{j}].#{field}" unless variant.key?(field)
      end
    end
  end

  def check_funding
    sources = @json["funding_sources"]
    unless sources.is_a?(Array) && !sources.empty?
      @errors << "funding_sources must be a non-empty array"
      return
    end
    sources.each_with_index do |source, i|
      unless source.is_a?(Hash)
        @errors << "funding_sources[#{i}] must be a hash"
        next
      end
      source = source.with_indifferent_access
      REQUIRED_FUNDING_SOURCE_FIELDS.each do |field|
        @missing_fields << "funding_sources[#{i}].#{field}" unless source.key?(field)
      end
    end
  end
end
