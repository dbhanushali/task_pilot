import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["submit", "error"]

  async submit(event) {
    event.preventDefault()
    this.errorTarget.hidden = true
    this.errorTarget.textContent = ""
    this.submitTarget.disabled = true

    const form = this.element
    const token = document.querySelector('meta[name="csrf-token"]')?.content

    try {
      const response = await fetch(form.action, {
        method: "POST",
        credentials: "same-origin",
        headers: {
          "Accept": "application/json",
          "Content-Type": "application/json",
          "X-CSRF-Token": token || ""
        },
        body: JSON.stringify({
          email: form.elements.email.value,
          password: form.elements.password.value,
          remember_me: Boolean(form.elements.remember_me?.checked)
        })
      })

      if (response.ok) {
        window.location.assign("/dashboard")
        return
      }

      const payload = await response.json().catch(() => ({}))
      this.showError(payload.error?.message || "Sign in could not be completed. Try again.")
    } catch (_error) {
      this.showError("Sign in could not be completed. Try again.")
    } finally {
      this.submitTarget.disabled = false
    }
  }

  showError(message) {
    this.errorTarget.textContent = message
    this.errorTarget.hidden = false
  }
}
