# frozen_string_literal: true

class ModalFormBuilder < ActionView::Helpers::FormBuilder
  # The Settings look (see .field* in application.css): muted 12 px labels over dark inputs.
  FIELD_CLASSES = {
    "check_box" => "field-check",
    "default" => "field-input"
  }.freeze
  LABEL_CLASSES = "inline-flex items-center gap-2 text-[12px] text-muted"
  REQUIRED_BADGE_CLASSES = "text-[12px] font-semibold text-muted/70"
  WRAPPER_CLASSES = "field mb-4"

  def method_missing(method_name, *args, &block)
    return super unless method_name.to_s.end_with?("_with_label")

    original_method = method_name.to_s.chomp("_with_label")
    return super unless respond_to?(original_method)

    name, *rest = args
    options = rest.extract_options!
    label_options = options[:label] || {}
    # label: { mark: false } leaves the word Required out where every field is (Sign in; owner, 2026-12-24).
    required = !options[:required].nil? && label_options[:mark] != false
    label_html =
      label(name, { class: LABEL_CLASSES }.merge(label_options.except(:text, :mark))) do |translation|
        @template.safe_join(
          [
            @template.content_tag(:span, label_options[:text] || translation),
            required ? @template.content_tag(:span, @template.t("helpers.required"), class: REQUIRED_BADGE_CLASSES) : nil
          ].compact
        )
      end
    field_html = public_send(
      original_method, name,
      *(rest + [{ class: "#{FIELD_CLASSES.fetch(original_method, FIELD_CLASSES['default'])} #{options[:class]}" }.merge(options.except(:class, :label))]), &block
    )

    @template.content_tag(:div, class: WRAPPER_CLASSES) do
      @template.safe_join([label_html, field_html])
    end
  end

  # The site's file picker (shared/_file_field) instead of the browser's own control.
  def file_field(method, options = {})
    @template.render("shared/file_field", input: super(method, options.merge(class: "file-field-input")))
  end

  def select(method, choices = nil, options = {}, html_options = {}, &block)
    @template.select(
      @object_name, method, choices, objectify_options(options),
      @default_html_options.merge(class: FIELD_CLASSES["default"]).merge(html_options), &block
    )
  end

  # On or off: a switch at the right of its words, the help line under them (SwitchHelper). switch: false keeps the
  # tick box in front of them, for a rule somebody accepts.
  def check_box_with_label(method, options = {}, checked_value = "1", unchecked_value = "0")
    options = options.dup
    words = options.delete(:label) || {}
    help = options.delete(:help)
    switch = options.delete(:switch) != false
    box = check_box(method, objectify_options({ class: switch ? "switch" : FIELD_CLASSES["check_box"] }.merge(options)),
                    checked_value, unchecked_value)
    text = words[:text] || object.class.human_attribute_name(method)
    return @template.tag.div(@template.switch_row(box, text, help: help), class: "mb-4") if switch

    @template.tag.label(@template.safe_join([box, @template.tag.span(text)]),
                        class: "mb-4 flex items-start gap-2 text-[13px] text-white")
  end

  def submit(value = nil, options = {})
    if value.is_a?(Hash)
      options = value
      value = nil
    end
    value ||= submit_default_value
    @template.button_tag(
      value,
      {
        form: @options.dig(:html, :id),
        class: @template.button_classes(:primary, size: :xs)
      }.merge(options)
    )
  end

  def respond_to_missing?(method_name, include_private = false)
    method_name.to_s.end_with?("_with_label") || super
  end
end
