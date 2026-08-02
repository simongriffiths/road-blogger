import { StatsPage } from './pages/StatsPage';

export function App() {
  return (
    <main className="app-shell">
      <header className="topbar">
        <div>
          <p className="eyebrow">ROAD Blogger</p>
          <h1>Admin Workspace</h1>
        </div>
        <span className="status-pill">Live reports</span>
      </header>

      <nav className="tabs" aria-label="Admin sections">
        <button className="tab tab--active" type="button" aria-current="page">
          Stats
        </button>
      </nav>

      <StatsPage />
    </main>
  );
}
