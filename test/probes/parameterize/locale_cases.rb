SHOP = {
  "write" => {
    "app/models/slug_probe.rb" => <<~RUBY
      class SlugProbe
        def encoding = Encoding::UTF_8
        def gsub!(*args) = self

        def slug
          I18n.backend.store_translations(:en, i18n: {transliterate: {rule: ->(_text) { self }}})
          "É".parameterize(separator: "", preserve_case: true, locale: :en)
        end
      end
    RUBY
  }
}.freeze
CASES = [["custom transliteration", nil, "Instance[%w[SlugProbe Object Kernel BasicObject]]", "SlugProbe#slug"]].freeze
