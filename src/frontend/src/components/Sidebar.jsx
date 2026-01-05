import React from 'react';

const Sidebar = ({ sessions, currentSessionId, onSelectSession, onNewSession }) => {
    return (
        <div className="sidebar">
            <div className="sidebar-header">
                <button className="new-chat-btn" onClick={onNewSession}>
                    <span>+</span> New Chat
                </button>
            </div>
            <ul className="session-list">
                {sessions.map((session) => (
                    <li
                        key={session.id}
                        className={`session-item ${session.id === currentSessionId ? 'active' : ''}`}
                        onClick={() => onSelectSession(session.id)}
                    >
                        {session.title || `Session ${session.id.substr(0, 8)}...`}
                    </li>
                ))}
            </ul>
        </div>
    );
};

export default Sidebar;
