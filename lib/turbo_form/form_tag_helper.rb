module TurboForm
  # Prepended onto ActionView::Helpers::FormTagHelper, which every button renders
  # through: the form builder's, SimpleForm's, and one outside the form that names
  # it with `form:`.
  module FormTagHelper
    def button_tag(content_or_options = nil, options = nil, &block)
      return super(absorb_button_trigger(content_or_options), &block) if content_or_options.is_a?(Hash)

      super(content_or_options, absorb_button_trigger(options.to_h), &block)
    end

    def submit_tag(value = 'Save changes', options = {})
      super(value, FormBuilder.absorb_trigger(options, self))
    end

    private
    # A button is a submit unless told otherwise, which would save the form
    # rather than trigger it.
    def absorb_button_trigger(options)
      attributes = FormBuilder.absorb_trigger(options, self)
      attributes.dig(:data, :turbo_form_trigger) ? { type: 'button', **attributes } : attributes
    end
  end
end
