import { Controller } from "@hotwired/stimulus"

// The verification page consumes the fragment before the module bundle loads.
export default class extends Controller {
  static targets = ["token", "password", "cancellationCode"]

  submitOnce(event) {
    const button = event.currentTarget.querySelector("input[type=submit]")
    if (button.disabled) event.preventDefault()
    button.disabled = true
  }

  clear() {
    this.tokenTarget.value = ""
    this.passwordTarget.value = ""
    this.cancellationCodeTarget.value = ""
    this.element.querySelectorAll("input[type=submit]").forEach((button) => { button.disabled = false })
  }
}
