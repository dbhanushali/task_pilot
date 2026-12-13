import { Controller } from "@hotwired/stimulus"

// Reads a verification or cancellation code from the link fragment, moves it
// into the form, and immediately drops the fragment from browser history.
// The code is never written to storage or sent in a request URL.
export default class extends Controller {
  static targets = ["token", "password", "cancellation", "cancellationCode"]

  connect() {
    const fragment = window.location.hash.slice(1)

    if (fragment) {
      window.history.replaceState(window.history.state, "", window.location.pathname)
    }

    const parameters = new URLSearchParams(fragment)
    const token = parameters.get("token")
    const cancellation = parameters.get("cancel")

    if (token) {
      this.tokenTarget.value = token
      this.tokenTarget.focus()
    } else if (cancellation) {
      this.cancellationCodeTarget.value = cancellation
      this.cancellationTarget.open = true
      this.cancellationCodeTarget.focus()
    }
  }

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
