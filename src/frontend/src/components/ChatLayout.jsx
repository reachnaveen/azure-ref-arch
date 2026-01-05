import React, { useEffect, useRef } from 'react';
import Sidebar from './Sidebar';
import ChatInput from './ChatInput';
import MessageBubble from './MessageBubble';

const ChatLayout = ({ messages, onSendMessage, sessions, currentSessionId, onSelectSession, onNewSession, isTyping }) => {
    const messagesEndRef = useRef(null);

    const scrollToBottom = () => {
        messagesEndRef.current?.scrollIntoView({ behavior: "smooth" });
    };

    useEffect(() => {
        scrollToBottom();
    }, [messages, isTyping]);

    return (
        <div className="app-container">
            <Sidebar
                sessions={sessions}
                currentSessionId={currentSessionId}
                onSelectSession={onSelectSession}
                onNewSession={onNewSession}
            />

            <div className="chat-area">
                <div className="chat-header">
                    <h2 className="chat-title">Agent Chat</h2>
                    <div style={{ fontSize: '0.9rem', color: 'var(--text-secondary)' }}>
                        {currentSessionId ? 'Active Session' : 'New Chat'}
                    </div>
                </div>

                <div className="chat-messages">
                    {messages.length === 0 ? (
                        <div className="empty-state">
                            <div className="empty-icon">✨</div>
                            <p>Start a conversation with your AI Agent</p>
                        </div>
                    ) : (
                        messages.map((msg, index) => (
                            <MessageBubble key={index} role={msg.role} content={msg.content} />
                        ))
                    )}

                    {isTyping && (
                        <div className="typing-indicator">
                            <div className="dot"></div>
                            <div className="dot"></div>
                            <div className="dot"></div>
                            Agent is thinking
                        </div>
                    )}
                    <div ref={messagesEndRef} />
                </div>

                <div className="input-area">
                    <ChatInput onSendMessage={onSendMessage} disabled={isTyping} />
                </div>
            </div>
        </div>
    );
};

export default ChatLayout;
