// The film loads and plays only when someone asks for it.
import { byId } from './page.js'

const film = byId('film-video')
const play = byId('film-play')

play.onclick = () => {
  play.hidden = true
  film.controls = true
  film.play().catch(() => {})
  film.focus({ preventScroll: true })
}

film.onended = () => {
  film.controls = false
  film.load() // back to the still picture
  play.hidden = false
  play.lastChild.textContent = 'Watch it again'
}
