import { useState } from 'react'
import './App.css'

function App() {
    const [input, setInput] = useState('')
    const [messages, setMessages] = useState([])
    const [loading, setLoading] = useState(false)

    const sendMessage = async () => {
        if (!input) return;

        const userMsg = { role: 'user', content: input };
        setMessages(prev => [...prev, userMsg]);
        setLoading(true);
        setInput('');

        try {
            const res = await fetch('/api/chat', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ message: input })
            });
            const data = await res.json();

            const botMsg = { role: 'assistant', content: data.content || "Error: No content" };
            setMessages(prev => [...prev, botMsg]);

            if (data.debug) {
                console.log("Debug Info:", data.debug);
            }

        } catch (err) {
            console.error(err);
            setMessages(prev => [...prev, { role: 'error', content: "Failed to send message" }]);
        } finally {
            setLoading(false);
        }
    }

    return (
        <div className="app-container">
            <header>
                <h1>Azure RAG Chat</h1>
            </header>
            <div className="chat-window">
                {messages.map((m, i) => (
                    <div key={i} className={`message ${m.role}`}>
                        <strong>{m.role === 'user' ? 'You' : 'AI'}:</strong> {m.content}
                    </div>
                ))}
                {loading && <div className="loading">Thinking...</div>}
            </div>
            <div className="input-area">
                <input
                    value={input}
                    onChange={e => setInput(e.target.value)}
                    onKeyDown={e => e.key === 'Enter' && sendMessage()}
                    placeholder="Ask a question..."
                />
                <button onClick={sendMessage} disabled={loading}>Send</button>
            </div>
        </div>
    )
}

export default App
