import React, { useState, useEffect } from 'react';
import ChatLayout from './components/ChatLayout';
import './index.css';

const API_URL = 'http://localhost:8000/api/chat';

function App() {
    // Session storage could be local, but for now in-memory on frontend as well to match backend memory
    const [sessions, setSessions] = useState([{ id: 'default', title: 'New Conversation', messages: [] }]);
    const [currentSessionId, setCurrentSessionId] = useState('default');
    const [isTyping, setIsTyping] = useState(false);

    const currentSession = sessions.find(s => s.id === currentSessionId) || sessions[0];

    const handleSendMessage = async (text) => {
        // Add User Message locally
        const userMsg = { role: 'user', content: text };

        setSessions(prev => prev.map(s =>
            s.id === currentSessionId
                ? { ...s, messages: [...s.messages, userMsg] }
                : s
        ));

        setIsTyping(true);

        try {
            const response = await fetch(API_URL, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({
                    message: text,
                    sessionId: currentSessionId
                })
            });

            if (!response.ok) throw new Error('Network response was not ok');

            const data = await response.json();

            const botMsg = { role: 'assistant', content: data.content };

            // Update Session with Bot Message
            // Also update session ID if backend assigned a new one (though we send ours)
            setSessions(prev => prev.map(s =>
                s.id === currentSessionId
                    ? { ...s, messages: [...s.messages, botMsg] }
                    : s
            ));

        } catch (error) {
            console.error("Chat Error:", error);
            const errorMsg = { role: 'assistant', content: "Sorry, I encountered an error connecting to the agent." };
            setSessions(prev => prev.map(s =>
                s.id === currentSessionId
                    ? { ...s, messages: [...s.messages, errorMsg] }
                    : s
            ));
        } finally {
            setIsTyping(false);
        }
    };

    const createNewSession = () => {
        const newId = Date.now().toString();
        const newSession = { id: newId, title: 'New Conversation', messages: [] };
        setSessions(prev => [newSession, ...prev]);
        setCurrentSessionId(newId);
    };

    return (
        <ChatLayout
            messages={currentSession.messages}
            onSendMessage={handleSendMessage}
            sessions={sessions}
            currentSessionId={currentSessionId}
            onSelectSession={setCurrentSessionId}
            onNewSession={createNewSession}
            isTyping={isTyping}
        />
    );
}

export default App;
