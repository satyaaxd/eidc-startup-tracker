import { useState, useEffect } from 'react'
import axios from 'axios'
import { Activity, Search, Server, FileJson } from 'lucide-react'
import './index.css'

const API_BASE = 'http://localhost:8000/api'

interface Lead {
  id: number
  deduplication_key: string
  institution_name: string
  startup_name: string | null
  summary: string
  stage: string
  domains: string
  support_needed: string
  affiliation_status: string
  evidence: string
  discovery_timestamp: string
}

function App() {
  const [leads, setLeads] = useState<Lead[]>([])
  const [status, setStatus] = useState<any>(null)
  const [isGathering, setIsGathering] = useState(false)
  const [filter, setFilter] = useState('all')
  const [health, setHealth] = useState(false)
  const [selectedJson, setSelectedJson] = useState<Lead | null>(null)

  const checkHealth = async () => {
    try {
      const res = await axios.get(`${API_BASE}/health`)
      setHealth(res.data.status === 'ok')
    } catch {
      setHealth(false)
    }
  }

  const fetchStatus = async () => {
    try {
      const res = await axios.get(`${API_BASE}/discovery/status`)
      setStatus(res.data)
      if (res.data.status === 'completed' || res.data.status.startsWith('failed')) {
        setIsGathering(false)
        fetchLeads()
      } else {
        setTimeout(fetchStatus, 2000)
      }
    } catch {
      // no jobs
    }
  }

  const fetchLeads = async () => {
    try {
      const res = await axios.get(`${API_BASE}/leads?affiliation=${filter}`)
      setLeads(res.data)
    } catch (e) {
      console.error(e)
    }
  }

  useEffect(() => {
    checkHealth()
    fetchStatus()
    fetchLeads()
  }, [filter])

  const handleGather = async () => {
    try {
      setIsGathering(true)
      await axios.post(`${API_BASE}/discovery/gather`)
      setTimeout(fetchStatus, 1000)
    } catch (e) {
      console.error(e)
      setIsGathering(false)
    }
  }

  return (
    <div className="app-container">
      <header>
        <div>
          <h1>College Startup Scout</h1>
          <p style={{ color: '#6b7280', margin: 0 }}>
            <Server size={14} style={{ marginRight: 4, color: health ? '#10b981' : '#ef4444' }}/> 
            Backend {health ? 'Connected' : 'Offline'}
          </p>
        </div>
        <button 
          className="gather-btn" 
          onClick={handleGather} 
          disabled={isGathering || !health}
        >
          {isGathering ? <Activity className="animate-spin" /> : <Search />}
          {isGathering ? 'Discovering...' : 'Gather'}
        </button>
      </header>

      {status && status.status === 'running' && (
        <div className="status-area">
          <Activity size={20} className="animate-spin" />
          <span>Active Discovery Job #{status.id} is running... Started at {new Date(status.started_at).toLocaleTimeString()}</span>
        </div>
      )}

      {status && status.status === 'completed' && (
        <div className="status-area" style={{ backgroundColor: '#dcfce7', color: '#166534' }}>
          <span>Job #{status.id} completed. Found {status.records_found} records.</span>
        </div>
      )}

      <div className="filters">
        <label>Affiliation Filter:</label>
        <select value={filter} onChange={(e) => setFilter(e.target.value)}>
          <option value="all">All</option>
          <option value="verified">Verified</option>
          <option value="probable">Probable</option>
          <option value="unverified">Unverified</option>
        </select>
      </div>

      <div className="grid">
        <div className="leads-list">
          {leads.length === 0 ? <p>No startup leads found. Click Gather to search.</p> : leads.map(lead => (
            <div key={lead.id} className="card" style={{ marginBottom: '1rem' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                <h3>{lead.startup_name || 'Unnamed Idea'}</h3>
                <button 
                  onClick={() => setSelectedJson(selectedJson?.id === lead.id ? null : lead)}
                  style={{ background: 'none', border: 'none', cursor: 'pointer', color: '#6b7280' }}
                >
                  <FileJson size={20} />
                </button>
              </div>
              <p>
                <span className={`badge ${lead.affiliation_status}`}>{lead.affiliation_status}</span>
                <span className="badge" style={{ backgroundColor: '#e0e7ff', color: '#3730a3' }}>{lead.stage}</span>
              </p>
              <p>{lead.summary}</p>
              <small style={{ color: '#6b7280' }}>{lead.institution_name} • Found {new Date(lead.discovery_timestamp).toLocaleDateString()}</small>
            </div>
          ))}
        </div>

        <div>
          {selectedJson && (
            <div className="card" style={{ position: 'sticky', top: '2rem' }}>
              <h3>JSON Preview</h3>
              <p style={{ fontSize: '0.875rem', color: '#4b5563' }}>Raw structured data for database record.</p>
              <pre className="json-preview">
                {JSON.stringify(selectedJson, null, 2)}
              </pre>
            </div>
          )}
        </div>
      </div>
    </div>
  )
}

export default App
